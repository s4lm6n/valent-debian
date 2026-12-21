// SPDX-License-Identifier: GPL-3.0-or-later
#include <gio/gio.h>
#include <libdex.h>
#include <valent.h>
#include <string.h>

GType valent_wayland_clipboard_get_type (void);
static GMainLoop *loop;
static GBytes *read_result;
static GError *error;
static gboolean write_ok;
static gboolean changed;

static void
read_done (GObject *obj, GAsyncResult *res, gpointer unused)
{
  read_result = valent_clipboard_adapter_read_bytes_finish (VALENT_CLIPBOARD_ADAPTER (obj), res, &error);
  g_main_loop_quit (loop);
}
static void
write_done (GObject *obj, GAsyncResult *res, gpointer unused)
{
  write_ok = valent_clipboard_adapter_write_bytes_finish (VALENT_CLIPBOARD_ADAPTER (obj), res, &error);
  g_main_loop_quit (loop);
}
static void
on_changed (ValentClipboardAdapter *adapter, gpointer unused)
{
  changed = TRUE;
}
static void
assert_text (ValentClipboardAdapter *adapter, const char *expected)
{
  g_clear_pointer (&read_result, g_bytes_unref);
  valent_clipboard_adapter_read_bytes (adapter, "text/plain;charset=utf-8", NULL, read_done, NULL);
  g_main_loop_run (loop);
  g_assert_no_error (error);
  g_assert_nonnull (read_result);
  gsize n;
  const char *text = g_bytes_get_data (read_result, &n);
  g_assert_cmpuint (n, ==, strlen (expected));
  g_assert_cmpmem (text, n, expected, strlen(expected));
}
static void
paste_done (GObject *obj, GAsyncResult *res, gpointer unused)
{
  g_autofree char *text = NULL;
  g_assert_true (g_subprocess_communicate_utf8_finish (G_SUBPROCESS (obj), res, &text, NULL, &error));
  g_assert_no_error (error);
  g_assert_true (g_subprocess_get_successful (G_SUBPROCESS (obj)));
  g_assert_cmpstr (text, ==, "Native write from Valent");
  g_main_loop_quit (loop);
}
int main (int argc, char **argv)
{
  dex_init ();
  g_autoptr (ValentClipboardAdapter) adapter = g_object_new (valent_wayland_clipboard_get_type (), NULL);
  if (argc == 2 && g_str_equal (argv[1], "--inactive"))
    {
      g_assert_cmpint (valent_extension_plugin_state_check (VALENT_EXTENSION (adapter), NULL),
                       ==, VALENT_PLUGIN_STATE_INACTIVE);
      return 0;
    }
  g_assert_cmpint (valent_extension_plugin_state_check (VALENT_EXTENSION (adapter), NULL),
                   ==, VALENT_PLUGIN_STATE_ACTIVE);
  loop = g_main_loop_new (NULL, FALSE);
  g_signal_connect (adapter, "changed", G_CALLBACK (on_changed), NULL);
  assert_text (adapter, "Initial Wayland clipboard");
  g_autoptr (GBytes) bytes = g_bytes_new_static ("Native write from Valent", sizeof ("Native write from Valent"));
  valent_clipboard_adapter_write_bytes (adapter, "text/plain;charset=utf-8", bytes, NULL, write_done, NULL);
  g_main_loop_run (loop);
  g_assert_no_error (error);
  g_assert_true (write_ok);
  g_autoptr (GSubprocess) paste = g_subprocess_new (G_SUBPROCESS_FLAGS_STDOUT_PIPE, &error,
      "wl-paste", "--no-newline", "--type", "text/plain;charset=utf-8", NULL);
  g_assert_no_error (error);
  g_subprocess_communicate_utf8_async (paste, NULL, NULL, paste_done, NULL);
  g_main_loop_run (loop);
  g_assert_true (changed);
  changed = FALSE;

  /* Another application replaces our source; background receives the offer. */
  g_autoptr (GSubprocess) copy = g_subprocess_new (G_SUBPROCESS_FLAGS_NONE, &error,
      "wl-copy", "--foreground", "--type", "text/plain;charset=utf-8",
      "Second Wayland clipboard", NULL);
  g_assert_no_error (error);
  while (!changed)
    g_main_context_iteration (NULL, TRUE);
  assert_text (adapter, "Second Wayland clipboard");
  g_subprocess_force_exit (copy);
  g_subprocess_wait (copy, NULL, NULL);
  valent_object_destroy (VALENT_OBJECT (adapter));
  g_clear_pointer (&read_result, g_bytes_unref);
  g_main_loop_unref (loop);
  g_print ("Native clipboard read, write, changed signal and source replacement: PASS\n");
  return 0;
}

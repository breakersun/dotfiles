using System;
using System.IO;
using System.Text;
using System.Windows.Forms;

static class RexClip {
    [STAThread]
    static int Main(string[] args) {
        string cmd = args.Length > 0 ? args[0] : "get";
        if (cmd == "get") {
            if (Clipboard.ContainsText()) {
                string text = Clipboard.GetText().Replace("\r\n", "\n").Replace("\r", "\n");
                byte[] bytes = new UTF8Encoding(false).GetBytes(text);
                using (Stream stdout = Console.OpenStandardOutput()) {
                    stdout.Write(bytes, 0, bytes.Length);
                }
            }
            return 0;
        }
        if (cmd == "set") {
            using (StreamReader sr = new StreamReader(Console.OpenStandardInput(), new UTF8Encoding(false))) {
                string text = sr.ReadToEnd();
                if (!string.IsNullOrEmpty(text)) {
                    Clipboard.SetText(text.Replace("\r\n", "\n").Replace("\n", "\r\n"));
                }
            }
            return 0;
        }
        return 1;
    }
}

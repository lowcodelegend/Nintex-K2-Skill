using System;
using System.Diagnostics;
using System.IO;
using System.Text.RegularExpressions;

namespace K2WebComponentCli
{
    // Preflight the exact bytes that will be passed to UploadDraft and RegisterControl.
    // Using the same parser here also protects direct EXE callers and third-party ZIPs.
    internal static class PackageValidation
    {
        private const int MaxBytes = 32 * 1024 * 1024;

        internal static byte[] ReadValidated(string path, string tag)
        {
            if (!Regex.IsMatch(tag, @"\A[a-z][a-z0-9]*(?:-[a-z0-9]+)+\z"))
                throw new CliException("Expected a lowercase hyphenated control tag.");
            if (!string.Equals(Path.GetExtension(path), ".zip", StringComparison.OrdinalIgnoreCase))
                throw new CliException("--package must be a .zip file.");
            byte[] bytes;
            using (var file = File.OpenRead(path))
            {
                if (file.Length == 0 || file.Length > MaxBytes)
                    throw new CliException("Expected a nonempty ZIP of at most 32 MiB.");
                using (var reader = new BinaryReader(file))
                    bytes = reader.ReadBytes((int)file.Length);
            }
            var validator = Path.GetFullPath(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,
                @"..\..\..\..\scripts\validate_web_component.py"));
            if (!File.Exists(validator))
                throw new CliException("Control validator is missing. Repair the skill installation.");
            var start = new ProcessStartInfo
            {
                FileName = Python(),
                Arguments = "-I -B -S -X utf8 \"" + validator + "\" --stdin-zip --tag " + tag,
                WorkingDirectory = Path.GetDirectoryName(validator),
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardInput = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                StandardErrorEncoding = System.Text.Encoding.UTF8
            };
            start.EnvironmentVariables.Clear();
            foreach (var key in new[] { "SystemRoot", "TEMP", "TMP", "Path" })
                start.EnvironmentVariables[key] = Environment.GetEnvironmentVariable(key);
            using (var process = Process.Start(start))
            {
                var output = process.StandardOutput.ReadToEndAsync();
                var error = process.StandardError.ReadToEndAsync();
                try
                {
                    if (!process.StandardInput.BaseStream.WriteAsync(bytes, 0, bytes.Length).Wait(15000))
                        throw new CliException("Timed out sending the package to the validator.");
                    process.StandardInput.Close();
                    if (!process.WaitForExit(30000))
                        throw new CliException("Control validation timed out.");
                    if (process.ExitCode != 0 || output.Result.Trim() != "Modern K2 Web Component: OK (" + tag + ")")
                        throw new CliException("Control preflight failed before connecting to K2. " + error.Result.Trim());
                    return bytes;
                }
                finally
                {
                    if (!process.HasExited) process.Kill();
                }
            }
        }

        private static string Python()
        {
            // Resolve only absolute PATH entries. Never execute a program from a control directory.
            foreach (var part in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator))
            {
                var directory = part.Trim().Trim('"');
                if (!Regex.IsMatch(directory, @"^[a-zA-Z]:[\\/]")) continue;
                var exe = Path.Combine(directory, "python.exe");
                if (File.Exists(exe)) return exe;
            }
            throw new CliException("Python 3 is required on PATH for offline ZIP validation.");
        }
    }
}

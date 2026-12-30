using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Security.Cryptography;
using System.Text.RegularExpressions;

namespace K2StyleProfilesCli
{
    internal sealed class AssetHost
    {
        private readonly StyleProfileManifest _manifest;

        public AssetHost(StyleProfileManifest manifest) { _manifest = manifest; }

        public void CheckInputs()
        {
            foreach (var file in _manifest.GetHostedAssets())
            {
                var source = _manifest.ResolveSource(file);
                if (!string.IsNullOrWhiteSpace(source) && !File.Exists(source))
                    throw new CliException("Style asset source not found: " + source);
                if (_manifest.Verification.RequireDesignerIsolation && !string.IsNullOrWhiteSpace(source))
                    ValidateDesignerIsolation(file, File.ReadAllText(source));
            }
            if (_manifest.Hosting.Enabled) CheckScriptAddresses();
            if (_manifest.Hosting.Enabled && _manifest.Hosting.ConfigureIis && !File.Exists(AppCmdPath))
                throw new CliException("IIS appcmd was not found: " + AppCmdPath);
        }

        public void CheckHostingPermission(bool allowIis)
        {
            if (!_manifest.Hosting.Enabled) return;
            var root = Path.GetFullPath(Environment.ExpandEnvironmentVariables(_manifest.Hosting.PhysicalPath));
            if (!allowIis && _manifest.Hosting.ConfigureIis)
                RequireMapping(root, false);
            else if (!_manifest.Hosting.ConfigureIis && !Directory.Exists(root))
                throw new CliException("Use an existing approved asset directory when configureIis is false.");
            CheckOwners(root);
        }

        // A script that loads a sheet nobody hosts leaves the menu without any style. K2 reports nothing.
        internal void CheckScriptAddresses()
        {
            var own = new HashSet<string>(_manifest.GetHostedAssets().Where(x => !string.IsNullOrWhiteSpace(x.Target)).Select(x => x.Target), StringComparer.OrdinalIgnoreCase);
            var root = Path.GetFullPath(Environment.ExpandEnvironmentVariables(_manifest.Hosting.PhysicalPath));
            var folder = _manifest.Hosting.VirtualPath.TrimEnd('/') + "/";
            foreach (var file in _manifest.GetHostedAssets().Where(x => x.Type == "js" && !string.IsNullOrWhiteSpace(x.Source)))
                foreach (Match match in Regex.Matches(File.ReadAllText(_manifest.ResolveSource(file)), Regex.Escape(folder) + @"([A-Za-z0-9._-]+\.(?:css|js))\b", RegexOptions.IgnoreCase))
                {
                    var name = match.Groups[1].Value;
                    if (!own.Contains(name) && !File.Exists(Path.Combine(root, name)))
                        throw new CliException(Path.GetFileName(file.Source) + " loads " + folder + name + ", but this manifest does not host a file with that name. Hosted names: " + string.Join(", ", own) + ". Use the same name in the script and in target.");
                }
        }

        // Which Style Profile hosted which file. Two applications can share a folder, but not a file name with different content.
        internal const string OwnerFile = ".k2style-owners";

        private static Dictionary<string, string> ReadOwners(string root)
        {
            var path = Path.Combine(root, OwnerFile);
            var owners = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            if (File.Exists(path))
                foreach (var parts in File.ReadAllLines(path).Select(x => x.Split(new[] { '|' }, 2)).Where(x => x.Length == 2)) owners[parts[0]] = parts[1];
            return owners;
        }

        private static void WriteOwners(string root, Dictionary<string, string> owners)
        {
            var path = Path.Combine(root, OwnerFile);
            if (owners.Count == 0) { if (File.Exists(path)) File.Delete(path); }
            else File.WriteAllLines(path, owners.OrderBy(x => x.Key).Select(x => x.Key + "|" + x.Value));
        }

        // A Style Profile that K2 already holds can have files from before owners were recorded.
        internal bool ProfileExists = true;

        internal void CheckOwners(string root)
        {
            if (!Directory.Exists(root)) return;
            var owners = ReadOwners(root);
            foreach (var file in _manifest.GetHostedAssets().Where(x => !string.IsNullOrWhiteSpace(x.Source)))
            {
                var destination = ResolveDestination(root, file.Target);
                string owner;
                var recorded = owners.TryGetValue(file.Target, out owner);
                if (!File.Exists(destination) || (recorded ? owner == _manifest.StyleProfile.SystemName : ProfileExists)) continue;
                var source = _manifest.ResolveSource(file);
                // Bytes from the manifest's own folder are already hosted in place.
                if (string.Equals(Path.GetFullPath(source), destination, StringComparison.OrdinalIgnoreCase) || HashesEqual(File.ReadAllBytes(source), File.ReadAllBytes(destination))) continue;
                throw new CliException("Refusing to replace " + destination + ". It has other content and belongs to " + (recorded ? "Style Profile '" + owner + "'" : "another application, or to files placed there by hand") +
                    ". Give this application its own hosting.virtualPath and physicalPath, or use other target names. If these files are yours, remove them first.");
            }
        }

        public void Deploy(bool allowIis)
        {
            if (!_manifest.Hosting.Enabled) return;
            CheckInputs();
            var root = Path.GetFullPath(Environment.ExpandEnvironmentVariables(_manifest.Hosting.PhysicalPath));
            CheckHostingPermission(allowIis);
            if (_manifest.Hosting.ConfigureIis)
            {
                if (allowIis) Directory.CreateDirectory(root);
                RequireMapping(root, allowIis);
            }
            CheckOwners(root);
            if (!Directory.Exists(root)) throw new CliException("Missing approved asset directory.");
            var owners = ReadOwners(root);
            foreach (var file in _manifest.GetHostedAssets().Where(x => !string.IsNullOrWhiteSpace(x.Source)))
            {
                var destination = ResolveDestination(root, file.Target);
                if (!string.Equals(_manifest.ResolveSource(file), destination, StringComparison.OrdinalIgnoreCase)) File.Copy(_manifest.ResolveSource(file), destination, true);
                if (!owners.ContainsKey(file.Target)) owners[file.Target] = _manifest.StyleProfile.SystemName;
                Console.WriteLine("Hosted " + file.Type.ToUpperInvariant() + ": " + destination);
            }
            WriteOwners(root, owners);
        }

        public void Verify()
        {
            CheckInputs();
            if (!_manifest.Verification.VerifyHttp) return;
            foreach (var file in _manifest.GetHostedAssets())
            {
                var url = _manifest.ResolveUrl(file);
                byte[] remote;
                try
                {
                    var request = (HttpWebRequest)WebRequest.Create(url);
                    request.Timeout = _manifest.Verification.HttpTimeoutSeconds * 1000;
                    request.AutomaticDecompression = DecompressionMethods.GZip | DecompressionMethods.Deflate;
                    using (var response = (HttpWebResponse)request.GetResponse())
                    using (var stream = response.GetResponseStream())
                    using (var memory = new MemoryStream())
                    {
                        stream.CopyTo(memory);
                        remote = memory.ToArray();
                        var expectedType = file.Type == "css" ? "css" : "javascript";
                        if ((response.ContentType ?? string.Empty).IndexOf(expectedType, StringComparison.OrdinalIgnoreCase) < 0)
                            throw new CliException("Hosted " + file.Type + " has unexpected content type '" + response.ContentType + "': " + url);
                    }
                }
                catch (WebException ex)
                {
                    var response = ex.Response as HttpWebResponse;
                    var suffix = response == null ? ex.Message : "HTTP " + (int)response.StatusCode;
                    throw new CliException("Hosted asset verification failed (" + suffix + "): " + url);
                }
                var source = _manifest.ResolveSource(file);
                if (!string.IsNullOrWhiteSpace(source))
                {
                    var local = File.ReadAllBytes(source);
                    if (!HashesEqual(local, remote))
                        throw new CliException("Hosted asset bytes do not match source: " + url);
                }
                Console.WriteLine("Asset HTTP verification: OK (" + url + ", " + remote.Length + " bytes)");
            }
        }

        public void CleanupFiles()
        {
            if (!_manifest.Hosting.Enabled) return;
            var root = Path.GetFullPath(Environment.ExpandEnvironmentVariables(_manifest.Hosting.PhysicalPath));
            var owners = ReadOwners(root);
            foreach (var file in _manifest.GetHostedAssets().Where(x => !string.IsNullOrWhiteSpace(x.Target)))
            {
                var destination = ResolveDestination(root, file.Target);
                string owner;
                if (owners.TryGetValue(file.Target, out owner) && owner != _manifest.StyleProfile.SystemName)
                {
                    Console.WriteLine("Kept hosted asset of Style Profile '" + owner + "': " + destination);
                    continue;
                }
                if (File.Exists(destination))
                {
                    File.Delete(destination);
                    Console.WriteLine("Removed hosted asset: " + destination);
                }
                owners.Remove(file.Target);
            }
            if (Directory.Exists(root)) WriteOwners(root, owners);
        }

        private void RequireMapping(string physicalPath, bool allowIis)
        {
            var key = _manifest.Hosting.ApplicationPath.TrimEnd('/') + _manifest.Hosting.VirtualPath;
            var existing = RunAppCmd("list vdir /app.name:\"" + _manifest.Hosting.ApplicationPath + "\" /path:" + _manifest.Hosting.VirtualPath + " /text:physicalPath", true).Trim();
            if (!string.IsNullOrWhiteSpace(existing))
            {
                if (!string.Equals(Path.GetFullPath(Environment.ExpandEnvironmentVariables(existing)), physicalPath, StringComparison.OrdinalIgnoreCase))
                    throw new CliException("IIS virtual directory '" + key + "' already points to a different path: " + existing);
                Console.WriteLine("IIS virtual directory: existing (" + key + ")");
                return;
            }
            if (!allowIis) throw new CliException("New IIS mapping refused. Use packaged assets, existing hosting, or explicitly authorize --allow-iis.");
            RunAppCmd("add vdir /app.name:\"" + _manifest.Hosting.ApplicationPath + "\" /path:" + _manifest.Hosting.VirtualPath + " /physicalPath:\"" + physicalPath + "\"", false);
            Console.WriteLine("IIS virtual directory: created (" + key + " -> " + physicalPath + ")");
        }

        private static string ResolveDestination(string root, string target)
        {
            var destination = Path.GetFullPath(Path.Combine(root, target));
            var prefix = root.TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar;
            if (!destination.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
                throw new CliException("Hosted target escapes hosting.physicalPath: " + target);
            return destination;
        }

        private static void ValidateDesignerIsolation(StyleFileOptions file, string content)
        {
            if (file.Type == "css")
            {
                if (content.IndexOf("html:not(.designer)", StringComparison.OrdinalIgnoreCase) < 0 &&
                    content.IndexOf("html:not([data-designer", StringComparison.OrdinalIgnoreCase) < 0 &&
                    content.IndexOf("k2style: designer-safe", StringComparison.OrdinalIgnoreCase) < 0)
                    throw new CliException("CSS must be runtime-scoped (for example html:not(.designer)) or carry a reviewed 'k2style: designer-safe' marker: " + file.Source);
            }
            else if (content.IndexOf("k2style: designer-guard", StringComparison.OrdinalIgnoreCase) < 0)
            {
                throw new CliException("JavaScript must carry the 'k2style: designer-guard' marker beside its early Designer-mode return: " + file.Source);
            }
        }

        private static bool HashesEqual(byte[] left, byte[] right)
        {
            using (var hash = SHA256.Create())
                return hash.ComputeHash(left).SequenceEqual(hash.ComputeHash(right));
        }

        private static string AppCmdPath
        {
            get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), @"System32\inetsrv\appcmd.exe"); }
        }

        private static string RunAppCmd(string arguments, bool allowNotFound)
        {
            var start = new ProcessStartInfo
            {
                FileName = AppCmdPath,
                Arguments = arguments,
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            };
            using (var process = Process.Start(start))
            {
                var output = process.StandardOutput.ReadToEnd();
                var error = process.StandardError.ReadToEnd();
                process.WaitForExit();
                if (process.ExitCode != 0 && !allowNotFound)
                    throw new CliException("IIS configuration failed: " + (string.IsNullOrWhiteSpace(error) ? output : error).Trim());
                return output;
            }
        }
    }
}

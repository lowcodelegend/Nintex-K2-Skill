using System;
using System.Data;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Xml;

namespace K2WebComponentCli
{
    internal static class RegisteredPackage
    {
        // The List method includes a K2 File XML field. Load returns metadata only.
        public static byte[] Read(DataRow row)
        {
            if (!row.Table.Columns.Contains("ZipFile") || row.IsNull("ZipFile"))
                throw new CliException("Management did not return the registered ZIP.");
            var settings = new XmlReaderSettings { DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null };
            var document = new XmlDocument { XmlResolver = null };
            using (var reader = XmlReader.Create(new StringReader(Convert.ToString(row["ZipFile"])), settings))
                document.Load(reader);
            var nodes = document.SelectNodes("/file/content");
            if (nodes.Count != 1) throw new CliException("Expected one K2 File content field.");
            var bytes = Convert.FromBase64String(nodes[0].InnerText);
            if (bytes.Length == 0) throw new CliException("K2 returned an empty ZIP.");
            // Preserve even an unsafe package as evidence. Never run any of its code.
            using (var archive = new System.IO.Compression.ZipArchive(new MemoryStream(bytes)))
                if (!archive.Entries.Any(e => string.Equals(e.FullName, "manifest.json", StringComparison.OrdinalIgnoreCase)))
                    throw new CliException("Expected a registered control ZIP with a manifest.");
            return bytes;
        }

        public static string Hash(byte[] bytes)
        {
            using (var sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(bytes)).Replace("-", "").ToLowerInvariant();
        }

        public static string Backup(DataRow row, string selectedPath)
        {
            var bytes = Read(row);
            var id = Guid.Parse(Convert.ToString(row["ID"])).ToString("D");
            var file = string.IsNullOrWhiteSpace(selectedPath)
                ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                               "K2Skills", "ControlBackups", id, DateTime.UtcNow.ToString("yyyyMMdd-HHmmss-fffffff") + ".zip")
                : Path.GetFullPath(selectedPath);
            if (!string.Equals(Path.GetExtension(file), ".zip", StringComparison.OrdinalIgnoreCase))
                throw new CliException("--backup requires a fresh .zip path.");
            var sidecar = file + ".sha256";
            if (File.Exists(file) || File.Exists(sidecar))
                throw new CliException("Backup already exists. Choose a fresh destination.");
            Directory.CreateDirectory(Path.GetDirectoryName(file));
            // CreateNew prevents replacing existing evidence, including during a race.
            using (var output = new FileStream(file, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            {
                output.Write(bytes, 0, bytes.Length);
                output.Flush(true);
            }
            var hash = Hash(bytes);
            if (Hash(File.ReadAllBytes(file)) != hash) throw new CliException("Backup read-back mismatch.");
            using (var writer = new StreamWriter(new FileStream(sidecar, FileMode.CreateNew, FileAccess.Write, FileShare.None), new UTF8Encoding(false)))
                writer.WriteLine(hash + "  " + Path.GetFileName(file));
            Console.WriteLine("Saved registered control {0} [{1}] SHA-256={2} backup={3}", row["Name"], id, hash, file);
            return hash;
        }
    }
}

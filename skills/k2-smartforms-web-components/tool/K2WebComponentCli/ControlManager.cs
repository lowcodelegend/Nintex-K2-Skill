using SourceCode.Forms.Management;
using System;
using System.Data;
using System.IO;
using System.Linq;
using SourceCode.Hosting.Client.BaseAPI;
using SourceCode.SmartObjects.Client;

namespace K2WebComponentCli
{
    // K2 permits further vendor metadata. Keep the known top-level vocabulary
    // typed for both preflight and editor schema discovery.
    public sealed class ComponentManifest
    {
        [ManifestField(Required=true)] public string DisplayName { get; set; }
        [ManifestField(Required=true)] public string TagName { get; set; }
        public string Description { get; set; }
        public string Icon { get; set; }
        public string[] DesigntimeScriptFileNames { get; set; }
        public string[] RuntimeScriptFileNames { get; set; }
        public string[] DesigntimeStyleFileNames { get; set; }
        public string[] RuntimeStyleFileNames { get; set; }
        public string ValuePropertyID { get; set; }
        public object[] Datatypes { get; set; }
        public object[] Events { get; set; }
        public object[] Supports { get; set; }
        public object[] Properties { get; set; }
    }

    internal sealed class ControlManager
    {
        private const string ManagementSmartObject = "com_K2_System_CustomControls_SmartObject_CustomControlManagement";
        private readonly Options _options;

        public ControlManager(Options options) { _options = options; }

        public void Doctor()
        {
            WithServer(server =>
            {
                var smartObject = server.GetSmartObject(ManagementSmartObject);
                var required = new[] { "List", "UploadDraft", "RegisterControl", "Delete", "Dependencies" };
                var available = smartObject.AllMethods.Select(method => method.Name).ToArray();
                foreach (var method in required)
                    if (!available.Contains(method, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("Modern custom-control management method is unavailable: " + method);
                var list = smartObject.AllMethods.First(m => m.Name == "List");
                if (!list.ReturnProperties.Cast<SmartProperty>().Any(p => p.Name == "ZipFile"))
                    throw new CliException("Management List must return ZipFile for backup and verification.");
                Console.WriteLine("K2 modern Web Component management: OK (" + _options.Host + ":" + _options.Port + ")");
                return 0;
            });
        }

        public void List()
        {
            var table = ExecuteList("List");
            foreach (DataRow row in table.Rows)
                Console.WriteLine(Value(row, "Name") + "\t" + Value(row, "DisplayName") + "\t" + Value(row, "ID") + "\tusage=" + Value(row, "Usage"));
            Console.WriteLine("Registered modern controls: " + table.Rows.Count);
        }

        public void Inspect(string tag)
        {
            WithServer(server =>
            {
                var row = Find(server, tag);
                if (row == null) throw new CliException("Unknown control " + tag);
                if (_options.ExpectedId.HasValue) CheckTarget(row);
                Console.WriteLine("Registered ZIP SHA-256={0}", RegisteredPackage.Hash(RegisteredPackage.Read(row)));
                CheckDependencies(server, row, false);
                CheckProfileLinks(tag, false);
                return 0;
            });
        }

        public void Backup(string tag)
        {
            WithServer(server =>
            {
                var row = Find(server, tag);
                if (row == null) throw new CliException("Unknown control " + tag);
                if (_options.ExpectedId.HasValue) CheckTarget(row);
                RegisteredPackage.Backup(row, _options.Backup);
                return 0;
            });
        }

        // The Management Dependencies method reports placements. A profile URL
        // can reference an unplaced control without adding any dependency row.
        private void CheckProfileLinks(string tag, bool changing)
        {
            var matches = 0; var approved = 0;
            var query = new System.Text.RegularExpressions.Regex(@"(?:[?&]|&amp;)controlName=" +
                System.Text.RegularExpressions.Regex.Escape(tag) + @"(?:[&#]|$)",
                System.Text.RegularExpressions.RegexOptions.IgnoreCase |
                System.Text.RegularExpressions.RegexOptions.CultureInvariant);
            using (var manager = new FormsManager())
            {
                try
                {
                    manager.CreateConnection();
                    manager.Connection.Open(ConnectionString());
                    foreach (StyleProfileInfo item in manager.GetStyleProfiles().StyleProfiles)
                    {
                        var definition = manager.GetStyleProfileDefinition(item.Guid);
                        if (string.IsNullOrWhiteSpace(definition))
                            throw new CliException("Incomplete Style Profile inventory. Inspect dependencies before changing a control.");
                        var profile = new SourceCode.Forms.Authoring.StyleProfile(definition, true);
                        var links = profile.Files.Cast<SourceCode.Forms.Authoring.CustomFile>()
                            .Count(file => query.IsMatch(Uri.UnescapeDataString(file.Url ?? string.Empty)));
                        if (links == 0) continue;
                        matches += links;
                        // Only the unplaced asset carrier of the same project may be revised under its own live profile.
                        if (changing && _options.LinkedProfile == item.Guid && !item.IsCheckedOut && tag.EndsWith("-profile-assets", StringComparison.Ordinal) &&
                            string.Equals(item.Name, tag.Substring(0, tag.Length - "-profile-assets".Length) + ".Workspace", StringComparison.OrdinalIgnoreCase))
                            approved += links;
                        Console.WriteLine("StyleProfile [{0}] v{1} checkout={2} links={3}", item.Guid, item.Version, item.IsCheckedOut, links);
                    }
                }
                finally
                {
                    if (manager.Connection != null) { manager.Connection.Close(); manager.Connection.Dispose(); }
                }
            }
            Console.WriteLine("Visible Style Profile links={0}", matches);
            if (changing && _options.LinkedProfile.HasValue && approved == 0)
                throw new CliException("--linked-profile must be the checked-in Style Profile of the same project that uses this asset carrier.");
            if (changing && matches != approved)
                throw new CliException("Style Profiles reference this control. Switch or detach every link before replacing or removing its files. To revise a project asset carrier, name its own profile with --linked-profile.");
        }

        private void CheckDependencies(SmartObjectClientServer server, DataRow row, bool updating)
        {
            var id = Value(row, "ID");
            var dependency = server.GetSmartObject(ManagementSmartObject);
            dependency.MethodToExecute = "Dependencies";
            Set(dependency, "ID", id);
            var table = server.ExecuteListDataTable(dependency);
            Console.WriteLine("{0} [{1}] direct dependencies={2}", Value(row,"Name"), id, table.Rows.Count);
            if (table.Rows.Count == 0)
            {
                if (updating && string.Equals(Value(row,"Usage"), "True", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Usage and dependency inventory disagree. Check Management.");
                return;
            }
            using (var manager = new FormsManager())
            {
                try
                {
                    manager.CreateConnection();
                    manager.Connection.Open(ConnectionString());
                    foreach (DataRow item in table.Rows)
                    {
                        var kind = Value(item, "Usage");
                        var key = Guid.Parse(Value(item,"ID"));
                        if (string.Equals(kind, "View", StringComparison.OrdinalIgnoreCase))
                        {
                            var view = manager.GetView(key);
                            Console.WriteLine("View {0} [{1}] v{2} checkout={3}", view.Name, key, view.Version, view.IsCheckedOut);
                            if (updating && view.IsCheckedOut) throw new CliException("Dependent View checked out.");
                            foreach (FormInfo form in manager.GetFormsForView(key).Forms) ReportForm(form, updating);
                        }
                        else if (string.Equals(kind, "Form", StringComparison.OrdinalIgnoreCase))
                            ReportForm(manager.GetForm(key), updating);
                        else
                            throw new CliException("Review unknown dependency type " + kind + " in Management.");
                    }
                }
                finally
                {
                    if (manager.Connection != null) { manager.Connection.Close(); manager.DeleteConnection(); }
                }
            }
        }

        private static void ReportForm(FormInfo form, bool updating)
        {
            Console.WriteLine("Form {0} [{1}] v{2} checkout={3}", form.Name, form.Guid, form.Version, form.IsCheckedOut);
            if (updating && form.IsCheckedOut) throw new CliException("Dependent Form checked out.");
        }

        private void CheckTarget(DataRow existing)
        {
            if (existing == null)
            {
                if (_options.ExpectedId.HasValue) throw new CliException("Expected an existing control. Refusing to create.");
                return;
            }
            if (!_options.ExpectedId.HasValue || Guid.Parse(Value(existing, "ID")) != _options.ExpectedId.Value)
                throw new CliException("Existing control. Inspect dependencies and back up the live ZIP, then pass its exact --expected-id for an authorized update.");
        }

        public void Deploy(string packagePath, string tag)
        {
            var bytes = PackageValidation.ReadValidated(packagePath, tag);
            using (var archive = new System.IO.Compression.ZipArchive(new MemoryStream(bytes)))
            {
                var entry = archive.GetEntry("manifest.json");
                if (entry == null || entry.Length > 1048576 || archive.Entries.Count(e => string.Equals(e.FullName, "manifest.json", StringComparison.OrdinalIgnoreCase)) != 1)
                    throw new CliException("Expected a single root manifest.json (max 1 MiB).");
                using (var reader = new StreamReader(entry.Open()))
                {
                    var json = new System.Web.Script.Serialization.JavaScriptSerializer();
                    var content=reader.ReadToEnd();
                    var manifest = json.Deserialize<System.Collections.Generic.Dictionary<string,object>>(content);
                    var component = json.Deserialize<ComponentManifest>(content);
                    object title, name;
                    if (!manifest.TryGetValue("displayName", out title) || !manifest.TryGetValue("tagName", out name) ||
                        component.TagName != tag || (string)name != tag || !(title is string) || component.DisplayName != (string)title ||
                        System.Text.RegularExpressions.Regex.Replace(((string)title).Trim().ToLowerInvariant(), @" +", "-") != tag)
                        throw new CliException("Use matching --tag, manifest.tagName and displayName, e.g. service-case-gantt and Service Case Gantt.");
                }
            }
            WithServer(server =>
            {
                var before = Find(server, tag);
                CheckTarget(before);
                string backupHash = null;
                if (before != null)
                {
                    CheckDependencies(server, before, true);
                    CheckProfileLinks(tag, true);
                    backupHash = RegisteredPackage.Backup(before, _options.Backup);
                }
                var draft = server.GetSmartObject(ManagementSmartObject);
                draft.MethodToExecute = "UploadDraft";
                SetFile(draft, "ZipFile", Path.GetFileName(packagePath), bytes);
                draft = server.ExecuteScalar(draft);
                RequireSuccess(draft, "UploadDraft");

                var displayName = Get(draft, "DisplayName");
                var description = Get(draft, "Description");
                if (string.IsNullOrWhiteSpace(displayName)) throw new CliException("UploadDraft did not return the manifest display name.");

                var existing = Find(server, tag);
                CheckTarget(existing);
                if (existing != null)
                {
                    if (RegisteredPackage.Hash(RegisteredPackage.Read(existing)) != backupHash)
                        throw new CliException("Registered ZIP changed after backup. Inspect again.");
                    CheckDependencies(server, existing, true);
                    CheckProfileLinks(tag, true);
                }
                var register = server.GetSmartObject(ManagementSmartObject);
                register.MethodToExecute = "RegisterControl";
                Set(register, "DisplayName", displayName);
                Set(register, "Description", description);
                SetFile(register, "ZipFile", Path.GetFileName(packagePath), bytes);
                CopyImage(draft, register, "IconFile");
                if (existing != null) Set(register, "ID", Value(existing, "ID"));
                register = server.ExecuteScalar(register);
                RequireSuccess(register, "RegisterControl");

                var live = Find(server, tag);
                if (live == null) throw new CliException("Control registration completed but '" + tag + "' was not returned by List.");
                if (existing != null && Guid.Parse(Value(live, "ID")) != _options.ExpectedId.Value)
                    throw new CliException("Control identity changed during update. Inspect before continuing.");
                if (RegisteredPackage.Hash(RegisteredPackage.Read(live)) != RegisteredPackage.Hash(bytes))
                    throw new CliException("K2 returned different ZIP bytes after registration. Inspect before continuing.");
                Console.WriteLine((existing == null ? "Registered" : "Updated") + " modern K2 Web Component: " + tag + " [" + Value(live, "ID") + "]");
                return 0;
            });
        }

        public void Verify(string tag)
        {
            WithServer(server =>
            {
                var row = Find(server, tag);
                if (row == null) throw new CliException("Registered modern control not found: " + tag);
                if (_options.ExpectedId.HasValue) CheckTarget(row);
                var hash = RegisteredPackage.Hash(RegisteredPackage.Read(row));
                if (!string.IsNullOrWhiteSpace(_options.Package))
                {
                    if (!File.Exists(_options.Package) || RegisteredPackage.Hash(File.ReadAllBytes(_options.Package)) != hash)
                        throw new CliException("Supplied ZIP does not match the registered package.");
                    Console.WriteLine("Matched registered ZIP SHA-256={0}", hash);
                }
                Console.WriteLine("Verified modern K2 Web Component: " + Value(row, "Name") + " [" + Value(row, "ID") + "], " + Value(row, "DisplayName"));
                return 0;
            });
        }

        private void RequireNoConsumers(SmartObjectClientServer server, DataRow row, string tag)
        {
            if (row == null) throw new CliException("Unknown control " + tag);
            CheckTarget(row);
            var id = Value(row, "ID");
            var dependencyObject = server.GetSmartObject(ManagementSmartObject);
            dependencyObject.MethodToExecute = "Dependencies";
            Set(dependencyObject, "ID", id);
            var dependencies = server.ExecuteListDataTable(dependencyObject);
            if (dependencies.Rows.Count > 0)
                throw new CliException("Control '" + tag + "' has " + dependencies.Rows.Count + " dependency row(s); remove it from Forms and Views before cleanup.");
            if (string.Equals(Value(row, "Usage"), "True", StringComparison.OrdinalIgnoreCase))
                throw new CliException("Usage and dependency inventory disagree. Check Management.");
            CheckProfileLinks(tag, true);
        }

        public void CheckRemoval(string tag)
        {
            WithServer(server =>
            {
                RequireNoConsumers(server, Find(server, tag), tag);
                Console.WriteLine("No visible placements or Style Profile links. No changes made.");
                return 0;
            });
        }

        public void Cleanup(string tag)
        {
            WithServer(server =>
            {
                var row = Find(server, tag);
                if (row == null) { Console.WriteLine("Modern K2 Web Component is already absent: " + tag); return 0; }
                RequireNoConsumers(server, row, tag);
                var id = Value(row, "ID");
                var hash = RegisteredPackage.Backup(row, _options.Backup);
                var current = Find(server, tag);
                CheckTarget(current);
                if (RegisteredPackage.Hash(RegisteredPackage.Read(current)) != hash)
                    throw new CliException("Control changed after backup. Inspect before deleting.");
                RequireNoConsumers(server, current, tag);
                var delete = server.GetSmartObject(ManagementSmartObject);
                delete.MethodToExecute = "Delete";
                Set(delete, "ID", id);
                delete = server.ExecuteScalar(delete);
                RequireSuccess(delete, "Delete");
                if (Find(server, tag) != null) throw new CliException("Control still appears in List after Delete: " + tag);
                Console.WriteLine("Deleted modern K2 Web Component: " + tag + " [" + id + "]");
                return 0;
            });
        }

        private DataTable ExecuteList(string method)
        {
            return WithServer(server =>
            {
                var smartObject = server.GetSmartObject(ManagementSmartObject);
                smartObject.MethodToExecute = method;
                return server.ExecuteListDataTable(smartObject);
            });
        }

        private static DataRow Find(SmartObjectClientServer server, string name)
        {
            var smartObject = server.GetSmartObject(ManagementSmartObject);
            smartObject.MethodToExecute = "List";
            var table = server.ExecuteListDataTable(smartObject);
            return table.Rows.Cast<DataRow>().FirstOrDefault(row => string.Equals(Value(row, "Name"), name, StringComparison.OrdinalIgnoreCase));
        }

        private static string Value(DataRow row, string name)
        {
            return row.Table.Columns.Contains(name) && row[name] != DBNull.Value ? Convert.ToString(row[name]) : string.Empty;
        }
        private static string Get(SmartObject smartObject, string name)
        {
            var property = smartObject.Properties.Cast<SmartProperty>().FirstOrDefault(item => string.Equals(item.Name, name, StringComparison.OrdinalIgnoreCase));
            return property == null ? string.Empty : property.Value;
        }
        private static void Set(SmartObject smartObject, string name, string value)
        {
            var property = smartObject.Properties.Cast<SmartProperty>().FirstOrDefault(item => string.Equals(item.Name, name, StringComparison.OrdinalIgnoreCase));
            if (property == null) throw new CliException("Custom-control management property is unavailable: " + name);
            property.Value = value ?? string.Empty;
        }
        private static void SetFile(SmartObject smartObject, string name, string fileName, byte[] bytes)
        {
            var property = smartObject.Properties.Cast<SmartProperty>().FirstOrDefault(item => string.Equals(item.Name, name, StringComparison.OrdinalIgnoreCase)) as SmartFileProperty;
            if (property == null) throw new CliException("Custom-control file property is unavailable: " + name);
            property.FileName = fileName;
            property.Content = Convert.ToBase64String(bytes);
        }
        private static void CopyImage(SmartObject from, SmartObject to, string name)
        {
            var source = from.Properties.Cast<SmartProperty>().FirstOrDefault(item => string.Equals(item.Name, name, StringComparison.OrdinalIgnoreCase)) as SmartImageProperty;
            var target = to.Properties.Cast<SmartProperty>().FirstOrDefault(item => string.Equals(item.Name, name, StringComparison.OrdinalIgnoreCase)) as SmartImageProperty;
            if (source == null || target == null || string.IsNullOrWhiteSpace(source.Content))
                throw new CliException("UploadDraft did not return the control icon.");
            target.FileName = source.FileName;
            target.Content = source.Content;
        }
        private static void RequireSuccess(SmartObject smartObject, string method)
        {
            var success = Get(smartObject, "Success");
            if (!string.IsNullOrWhiteSpace(success) && !string.Equals(success, "true", StringComparison.OrdinalIgnoreCase))
                throw new CliException(method + " reported failure.");
        }

        private T WithServer<T>(Func<SmartObjectClientServer, T> action)
        {
            var server = new SmartObjectClientServer();
            try
            {
                server.CreateConnection();
                server.Connection.Open(ConnectionString());
                return action(server);
            }
            finally
            {
                if (server.Connection != null)
                {
                    server.Connection.Close();
                    server.DeleteConnection();
                }
            }
        }
        private string ConnectionString()
        {
            var builder = new SCConnectionStringBuilder
            {
                Authenticate = true, Host = _options.Host, Port = (uint)_options.Port,
                Integrated = _options.Integrated, IsPrimaryLogin = true, SecurityLabelName = _options.SecurityLabel
            };
            if (!_options.Integrated)
            {
                if (string.IsNullOrWhiteSpace(_options.UserName) || string.IsNullOrWhiteSpace(_options.PasswordEnvironmentVariable))
                    throw new CliException("Non-integrated authentication requires --user and --password-env.");
                var password = Environment.GetEnvironmentVariable(_options.PasswordEnvironmentVariable);
                if (string.IsNullOrWhiteSpace(password)) throw new CliException("Password environment variable is empty: " + _options.PasswordEnvironmentVariable);
                builder.WindowsDomain = _options.Domain;
                builder.UserID = _options.UserName;
                builder.Password = password;
                builder.CachePassword = false;
            }
            return builder.ConnectionString;
        }
    }
}

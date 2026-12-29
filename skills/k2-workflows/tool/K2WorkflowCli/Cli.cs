using System;
using System.IO;
using System.Linq;

namespace K2WorkflowCli
{
    internal static class Cli
    {
        public static int Run(string[] args)
        {
            if (args.Length == 0 || Has(args, "--help") || Has(args, "-h")) { Help(); return 0; }
            var command = args[0].ToLowerInvariant();
            if (command == "version") { Console.WriteLine("k2wf 0.27.6"); return 0; }
            if (command == "selftest") { SelfTests.Run(); return 0; }
            if (command == "doctor")
            {
                WorkflowImporter.Doctor(args.Length > 1 ? WorkflowManifest.Load(args[1]).K2 : null, Value(args, "--importer"));
                return 0;
            }
            if (args.Length < 2) throw new CliException("A manifest path is required.");
            var manifest = WorkflowManifest.Load(args[1]);
            if (command == "validate")
            {
                WorkflowImporter.ReportTaskLabels(manifest.Workflow);
                WorkflowManifest.ReportUnguardedStart(manifest.Workflow);
                WorkflowManifest.ReportLocalTaskLinks(manifest.Workflow);
                WorkflowManifest.ReportHiddenStart(manifest.Workflow);
                Console.WriteLine("Validated workflow " + manifest.Workflow.Name);
                return 0;
            }
            if (command == "deploy" || command == "import-draft")
            {
                RequireConfirm(args);
                WorkflowManifest.ReportHiddenStart(manifest.Workflow);
                var activate = Has(args, "--activate");
                if (activate && (command != "deploy" || !manifest.Workflow.Publish))
                    throw new CliException("--activate requires deploy and workflow.publish=true.");
                int savedId = WorkflowImporter.ImportDraft(manifest, Value(args, "--importer"), activate);
                if (activate) using (var manager = new WorkflowManager(manifest)) manager.Activate(savedId, false);
                return 0;
            }
            if (command == "plan")
            {
                WorkflowManifest.ReportUnguardedStart(manifest.Workflow);
                WorkflowImporter.Plan(manifest);
                return 0;
            }
            if (command == "render")
            {
                var output = Value(args, "--output");
                if (string.IsNullOrWhiteSpace(output)) throw new CliException("render requires --output <file>.");
                var fullPath = Path.GetFullPath(output);
                var definition = WorkflowImporter.Render(manifest);
                Directory.CreateDirectory(Path.GetDirectoryName(fullPath));
                File.WriteAllText(fullPath, definition.ToString(Newtonsoft.Json.Formatting.None));
                Console.WriteLine("Rendered: " + fullPath);
                WorkflowManager.ReportTaskAssignmentPolicy(manifest.Workflow);
                return 0;
            }
            using (var manager = new WorkflowManager(manifest))
            {
                switch (command)
                {
                    case "export":
                        var exportOutput = Value(args, "--output");
                        if (string.IsNullOrWhiteSpace(exportOutput)) throw new CliException("export requires --output <file>.");
                        manager.Export(Path.GetFullPath(exportOutput));
                        return 0;
                    case "export-id":
                        int exportId;
                        if (!int.TryParse(Value(args, "--id"), out exportId)) throw new CliException("export-id requires --id <Designer-process-id>.");
                        var byIdOutput = Value(args, "--output");
                        if (string.IsNullOrWhiteSpace(byIdOutput)) throw new CliException("export-id requires --output <file>.");
                        manager.ExportById(exportId, Path.GetFullPath(byIdOutput));
                        return 0;
                    case "start": RequireConfirm(args); manager.Start(ParseData(args), Value(args, "--item")); return 0;
                    case "status": manager.RuntimeStatus(); return 0;
                    case "instance-data":
                        int instanceId;
                        if (!int.TryParse(Value(args, "--id"), out instanceId)) throw new CliException("instance-data requires --id <process-instance-id>.");
                        manager.ReportInstanceData(instanceId); return 0;
                    case "worklist": manager.ReportWorklist(); return 0;
                    case "action":
                        RequireConfirm(args);
                        var serial = Value(args, "--serial"); var action = Value(args, "--action");
                        if (string.IsNullOrWhiteSpace(serial) || string.IsNullOrWhiteSpace(action)) throw new CliException("action requires --serial <serial-number> --action <action-name>.");
                        manager.ExecuteAction(serial, action); return 0;
                    case "inspect": manager.Inspect(); return 0;
                    case "integrate":
                    case "activate":
                        RequireConfirm(args);
                        int expectedId;
                        if (!int.TryParse(Value(args, "--id"), out expectedId)) throw new CliException("Supply the inspected draft --id.");
                        manager.Activate(expectedId, command == "integrate");
                        return 0;
                    case "verify": manager.Verify(); return 0;
                    case "unlock": RequireConfirm(args); manager.Unlock(); return 0;
                    case "cleanup": RequireConfirm(args); manager.Cleanup(Has(args, "--delete-deployed"), Has(args, "--defer-smartforms-integration"), Has(args, "--delete-root-category")); return 0;
                    default: throw new CliException("Unknown command: " + command);
                }
            }
        }

        private static bool Has(string[] args, string option) { return args.Any(x => string.Equals(x, option, StringComparison.OrdinalIgnoreCase)); }
        private static string Value(string[] args, string option)
        {
            for (var i = 0; i < args.Length - 1; i++) if (string.Equals(args[i], option, StringComparison.OrdinalIgnoreCase)) return args[i + 1];
            return null;
        }
        private static void RequireConfirm(string[] args) { if (!Has(args, "--confirm")) throw new CliException("This command changes K2. Re-run with --confirm after reviewing plan."); }
        private static System.Collections.Generic.IDictionary<string, string> ParseData(string[] args)
        {
            var values = new System.Collections.Generic.Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (var i = 2; i < args.Length - 1; i++) if (string.Equals(args[i], "--data", StringComparison.OrdinalIgnoreCase))
            {
                var pair = args[++i]; var split = pair.IndexOf('=');
                if (split < 1) throw new CliException("--data requires Name=Value.");
                values[pair.Substring(0, split)] = pair.Substring(split + 1);
            }
            return values;
        }
        private static void Help()
        {
            Console.WriteLine("k2wf 0.27.6 - K2 Five HTML5 Workflow Designer JSON CLI");
            Console.WriteLine("Commands:");
            Console.WriteLine("  doctor [manifest.json] [--importer <SmartObject GUID>]");
            Console.WriteLine("  validate <manifest.json>");
            Console.WriteLine("  plan <manifest.json>");
            Console.WriteLine("  render <manifest.json> --output <workflow.json>");
            Console.WriteLine("  export <manifest.json> --output <workflow.json>");
            Console.WriteLine("  export-id <connection-manifest.json> --id <Designer-id> --output <workflow.json>");
            Console.WriteLine("  deploy <manifest.json> [--activate] [--importer <SmartObject GUID>] --confirm   Import a Designer draft");
            Console.WriteLine("  import-draft <manifest.json> [--importer <SmartObject GUID>] --confirm   Alias for deploy");
            Console.WriteLine("  start <manifest.json> [--item primary-key] [--data Name=Value] --confirm");
            Console.WriteLine("  status <manifest.json>");
            Console.WriteLine("  instance-data <manifest.json> --id <process-instance-id>");
            Console.WriteLine("  worklist <manifest.json>");
            Console.WriteLine("  action <manifest.json> --serial <serial-number> --action <action-name> --confirm");
            Console.WriteLine("  inspect <manifest.json>");
            Console.WriteLine("  integrate|activate <manifest.json> --id <draft-id> --confirm");
            Console.WriteLine("  verify <manifest.json>");
            Console.WriteLine("  unlock <manifest.json> --confirm");
            Console.WriteLine("  cleanup <manifest.json> --confirm [--delete-deployed] [--defer-smartforms-integration] [--delete-root-category]");
            Console.WriteLine("  version");
            Console.WriteLine("  selftest");
        }
    }
}

using System;
using System.Collections.Generic;
using System.Linq;

namespace K2SmartFormsCli
{
    internal static class Cli
    {
        public static int Run(string[] args)
        {
            if (args == null || args.Length == 0 || IsHelp(args[0]))
            {
                PrintHelp();
                return 0;
            }

            var command = args[0].ToLowerInvariant();
            var options = ParseOptions(args.Skip(1).ToArray());
            if (command == "version")
            {
                PrintVersion();
                return 0;
            }
            if (command == "selftest")
            {
                SelfTests.Run();
                return 0;
            }

            var manifest = SmartFormsManifest.Load(GetOption(options, "manifest", true));
            var authoring = command == "validate" || command == "plan" || command == "doctor" || command == "deploy";
            foreach (var form in manifest.Application.Forms)
                FormPreFillRules.CheckChartCoverage(form, manifest.Application.Views, authoring);
            if (authoring)
                foreach (var warning in manifest.Application.Views.SelectMany(RuntimeState.PanelWarnings).Concat(RuntimeState.TypedKeyWarnings(manifest.Application)).Concat(RuntimeState.TaskListWarnings(manifest.Application)).Concat(RuntimeState.UnlinkedFormWarnings(manifest.Application)))
                    Console.WriteLine("WARNING: " + warning);
            if (command == "validate")
            {
                if (options.Count != 1) throw new CliException("Use validate --manifest <path>.");
                Console.WriteLine("LOCAL VALIDATION SUCCEEDED: " + manifest.Name +
                    " (" + manifest.Application.Views.Count + " View(s), " + manifest.Application.Forms.Count +
                    " Form(s)). Live dependencies and behavior require verification.");
                return 0;
            }
            var manager = new SmartFormsManager(manifest);

            switch (command)
            {
                case "doctor":
                    PrintVersion();
                    Console.WriteLine("K2 install: " + RuntimeAssemblyResolver.InstallDirectory);
                    manager.CheckConnectionAndInputs();
                    Console.WriteLine("DOCTOR SUCCEEDED: " + manifest.Name);
                    return 0;

                case "plan":
                    PrintPlan(manifest, manager);
                    return 0;

                case "deploy":
                    RequireConfirmation(options, "deploy");
                    var resume = HasFlag(options, "resume");
                    var formsOnly = HasFlag(options, "forms-only");
                    if (resume && formsOnly) throw new CliException("Use either --resume or --forms-only, not both.");
                    manager.Deploy(resume, formsOnly);
                    manager.Verify();
                    Console.WriteLine("DEPLOYMENT SUCCEEDED: " + manifest.Name);
                    return 0;

                case "verify":
                    manager.CheckConnectionAndInputs();
                    manager.Verify();
                    Console.WriteLine("VERIFICATION SUCCEEDED: " + manifest.Name);
                    return 0;

                case "reconcile":
                    RequireConfirmation(options, "reconcile");
                    manager.CheckConnectionAndInputs();
                    manager.ReconcileMasterDetail();
                    Console.WriteLine("RECONCILIATION SUCCEEDED: " + manifest.Name);
                    return 0;

                case "repair-view":
                    RequireConfirmation(options, "repair-view");
                    manager.CheckConnectionAndInputs();
                    Guid expectedViewId;
                    var expectedViewIdValue = GetOption(options, "expected-id", true);
                    if (!Guid.TryParse(expectedViewIdValue, out expectedViewId))
                        throw new CliException("Invalid --expected-id GUID: " + expectedViewIdValue);
                    manager.RepairView(
                        GetOption(options, "view", true),
                        expectedViewId,
                        GetOption(options, "backup", true));
                    Console.WriteLine("VIEW REPAIR SUCCEEDED: " + manifest.Name);
                    return 0;

                case "inspect":
                    Inspect(manager);
                    return 0;

                case "controls":
                    var controlName = GetOption(options, "name", false);
                    if (string.IsNullOrWhiteSpace(controlName)) manager.ListControlTypes();
                    else manager.DescribeControlType(controlName);
                    return 0;

                case "find-control-usage":
                    manager.FindViewsUsingControl(GetOption(options, "type", true));
                    return 0;

                case "view-definition":
                    manager.PrintViewDefinition(GetOption(options, "view", true));
                    return 0;

                case "form-definition":
                    manager.PrintFormDefinition(GetOption(options, "form", true));
                    return 0;

                case "view-control-definition":
                    manager.PrintViewControlDefinition(GetOption(options, "view", true), GetOption(options, "type", true));
                    return 0;

                case "roundtrip-form":
                    RequireConfirmation(options,"roundtrip-form");
                    manager.CheckConnectionAndInputs();
                    manager.RoundTripForm(GetOption(options,"form",true),Guid.Parse(GetOption(options,"expected-id",true)),GetOption(options,"backup",true));
                    return 0;

                case "checkin":
                    RequireConfirmation(options, "checkin");
                    manager.CheckInForm(GetOption(options, "form", true));
                    Console.WriteLine("CHECKIN SUCCEEDED: " + manifest.Name);
                    return 0;

                case "cleanup":
                    RequireConfirmation(options, "cleanup");
                    manager.Cleanup(HasFlag(options, "manifest-only"), HasFlag(options, "delete-root-category"));
                    Console.WriteLine("CLEANUP SUCCEEDED: " + manifest.Name);
                    return 0;

                default:
                    throw new CliException("Unknown command: " + command);
            }
        }

        private static void PrintPlan(SmartFormsManifest manifest, SmartFormsManager manager)
        {
            manager.CheckConnectionAndInputs();
            var states = manager.GetArtifactStates();
            var dependencies = manager.GetExternalDependencies();

            Console.WriteLine("Plan: " + manifest.Name);
            Console.WriteLine("  Application category: " + manifest.Application.RootCategoryPath);
            Console.WriteLine("  Views category: " + manifest.Application.ViewsCategoryPath);
            Console.WriteLine("  Forms category: " + manifest.Application.FormsCategoryPath);
            if (manifest.Application.Views.Any(x => x.Area == "admin") || manifest.Application.Forms.Any(x => x.Area == "admin"))
            {
                Console.WriteLine("  Admin views category: " + manifest.Application.AdminViewsCategoryPath);
                Console.WriteLine("  Admin forms category: " + manifest.Application.AdminFormsCategoryPath);
            }
            Console.WriteLine("  Theme: " + manifest.Application.Theme);
            Console.WriteLine("  Style profile: " + (string.IsNullOrWhiteSpace(manifest.Application.StyleProfile) ? "(none)" : manifest.Application.StyleProfile));
            foreach (var state in states)
            {
                string action;
                var declaredView = string.Equals(state.Kind, "View", StringComparison.OrdinalIgnoreCase)
                    ? manifest.Application.Views.FirstOrDefault(x => string.Equals(x.Name, state.Name, StringComparison.OrdinalIgnoreCase))
                    : null;
                if (declaredView != null && declaredView.ReuseExisting)
                    action = state.Exists ? "reuse existing (" + state.Guid + ", v" + state.Version + ")" : "blocked: reusable dependency is missing";
                else if (!state.Exists) action = "create";
                else if (manifest.Application.ReplaceExisting) action = "replace (" + state.Guid + ", v" + state.Version + ")";
                else action = "conflict: exists and replacement is disabled (" + state.Guid + ", v" + state.Version + ")";
                Console.WriteLine("  " + state.Kind + ": " + action + " " + state.Name);
            }
            foreach (var view in manifest.Application.Views)
            {
                if (view.ListSearch != null)
                    Console.WriteLine("    Manual List search " + view.Name + "." + view.DefaultListMethod + " via " +
                        view.ListSearch.ButtonText + " (" + string.Join(", ", view.ListSearch.Inputs.Select(i => i.TargetType + " " + i.Target)) + ")");
                Console.WriteLine("    " + view.Type + " <= " + view.SmartObject + " [" + string.Join(",", view.Properties.ToArray()) + "], category=" + manifest.Application.GetViewCategoryPath(view) + ", lookups=" + view.LookupControls.Count + ", validations=" + view.Validations.Count);
            }
            foreach (var form in manifest.Application.Forms)
            {
                var usesStyleProfile = FormFrameworkUsage.UsesStyleProfile(manifest.Application, form);
                var usesCommonHeader = FormFrameworkUsage.UsesCommonHeader(manifest.Application, form);
                var commonFooterMode = !usesCommonHeader || form.UseCommonFooter == false ? "none" :
                    form.UseCommonFooter == true ? "selected" : "inherit selected header contract";
                Console.WriteLine("    form views: " + form.Name + " <= [" + string.Join(", ", form.Views.Select(x => x + " title='" + form.ResolveViewTitle(x) + "'").ToArray()) + "], category=" + manifest.Application.GetFormCategoryPath(form) + ", legacyTheme=" + form.UseLegacyTheme.ToString().ToLowerInvariant() + ", styleProfile=" + (usesStyleProfile ? "selected" : "none") + ", commonHeader=" + (usesCommonHeader ? "selected" : "none") + ", commonFooter=" + commonFooterMode + ", tabs=" + form.Tabs.Count + ", worklist=" + form.Tabs.Any(x => x.Worklist != null).ToString().ToLowerInvariant());
                Console.WriteLine("      " + FormPreFillRules.Errata(form));
                foreach (var tab in form.Tabs)
                    Console.WriteLine("      tab: " + tab.Name + " <= " + (tab.Worklist != null ? "native Worklist control" : "[" + string.Join(", ", tab.Views.ToArray()) + "]"));
                foreach (var navigation in form.ListClickTabNavigation)
                    Console.WriteLine("      list click: " + navigation.SourceView + " -> load selected item -> tab '" + navigation.TargetTab + "'");
                if (form.MasterDetail != null)
                    Console.WriteLine("      master-detail: " + form.MasterDetail.MasterView + "." + form.MasterDetail.MasterKeyProperty + " -> [" + string.Join(", ", form.MasterDetail.Details.Select(x => x.View + "." + x.ForeignKeyProperty).ToArray()) + "]; Form key transfers plus View-owned persistence/load events");
                if (form.GuidedJourney != null)
                    Console.WriteLine("      guided journey: " + form.GuidedJourney.Title + " [" +
                        string.Join(" -> ", form.GuidedJourney.Steps.Select(x => x.Label + " (" + x.Advance + ")").ToArray()) +
                        "]; Form-supported progress text, current-screen validation, Back/Continue, Save, Review, " +
                        (form.WorkflowStartButton != null ? "workflow Submit" : "saved-draft Finish"));
            }
            if (dependencies.Count > 0)
            {
                foreach (var dependency in dependencies)
                    Console.WriteLine("  BLOCKED external dependency: " + dependency.Key + " -> " + string.Join(", ", dependency.Value.ToArray()));
            }
            Console.WriteLine("  Verify: " + manifest.Verification.ExpectedViews.Count + " view(s), " + manifest.Verification.ExpectedForms.Count + " form(s), runtime=" + manifest.Verification.SmokeTestRuntime);
        }

        private static void Inspect(SmartFormsManager manager)
        {
            foreach (var state in manager.GetArtifactStates().OrderBy(x => x.Kind).ThenBy(x => x.Name))
            {
                if (!state.Exists)
                {
                    Console.WriteLine(state.Kind + ": absent (" + state.Name + ")");
                    continue;
                }
                var themeMode = state.Kind == "Form" ? ", styleProfile=" + (string.IsNullOrWhiteSpace(state.StyleProfile) ? "none" : state.StyleProfile) + ", legacyTheme=" + (state.UseLegacyTheme.HasValue ? state.UseLegacyTheme.Value.ToString().ToLowerInvariant() : "<unset>") : string.Empty;
                Console.WriteLine(state.Kind + ": " + state.Name + " (" + state.Guid + ", v" + state.Version + ", " + state.Type + ", category " + state.CategoryPath + ", checkedOut=" + state.CheckedOut + themeMode + ")");
            }
        }

        private static Dictionary<string, string> ParseOptions(string[] args)
        {
            var result = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (var index = 0; index < args.Length; index++)
            {
                var token = args[index];
                if (!token.StartsWith("--", StringComparison.Ordinal)) throw new CliException("Unexpected argument: " + token);
                var name = token.Substring(2);
                if (name.Length == 0) throw new CliException("Invalid option: " + token);
                if (index + 1 < args.Length && !args[index + 1].StartsWith("--", StringComparison.Ordinal))
                    result[name] = args[++index];
                else
                    result[name] = "true";
            }
            return result;
        }

        private static string GetOption(Dictionary<string, string> options, string name, bool required)
        {
            string value;
            if (options.TryGetValue(name, out value)) return value;
            if (required) throw new CliException("Missing required option --" + name + ".");
            return null;
        }

        private static bool HasFlag(Dictionary<string, string> options, string name)
        {
            string value;
            return options.TryGetValue(name, out value) && string.Equals(value, "true", StringComparison.OrdinalIgnoreCase);
        }

        private static void RequireConfirmation(Dictionary<string, string> options, string command)
        {
            if (!HasFlag(options, "confirm"))
                throw new CliException("The " + command + " command changes K2 state. Review 'plan' and rerun with --confirm.");
        }

        private static bool IsHelp(string value)
        {
            return value == "help" || value == "--help" || value == "-h" || value == "/?";
        }

        private static void PrintVersion()
        {
            Console.WriteLine("k2forms 0.82.10");
        }

        private static void PrintHelp()
        {
            Console.WriteLine("k2forms - generate CRUD SmartForms over K2 SmartObjects");
            Console.WriteLine();
            Console.WriteLine("Usage:");
            Console.WriteLine("  k2forms validate --manifest <path>  (local contract only)");
            Console.WriteLine("  k2forms doctor  --manifest <path>");
            Console.WriteLine("  k2forms plan    --manifest <path>");
            Console.WriteLine("  k2forms deploy  --manifest <path> --confirm [--resume | --forms-only]");
            Console.WriteLine("  k2forms verify  --manifest <path>");
            Console.WriteLine("  k2forms reconcile --manifest <path> --confirm");
            Console.WriteLine("  k2forms repair-view --manifest <path> --view <exact-name> --expected-id <guid> --backup <path> --confirm");
            Console.WriteLine("  k2forms inspect --manifest <path>");
            Console.WriteLine("  k2forms controls --manifest <path> [--name <control>]");
            Console.WriteLine("  k2forms find-control-usage --manifest <path> --type <control>");
            Console.WriteLine("  k2forms view-definition --manifest <path> --view <exact-name>");
            Console.WriteLine("  k2forms form-definition --manifest <path> --form <exact-name>");
            Console.WriteLine("  k2forms view-control-definition --manifest <path> --view <exact-name> --type <control>");
            Console.WriteLine("  k2forms roundtrip-form --manifest <path> --form <exact-name> --expected-id <guid> --backup <new-file> --confirm");
            Console.WriteLine("  k2forms checkin --manifest <path> --form <exact-name> --confirm");
            Console.WriteLine("  k2forms cleanup --manifest <path> --confirm [--manifest-only] [--delete-root-category]");
            Console.WriteLine("  k2forms version");
            Console.WriteLine("  k2forms selftest");
            Console.WriteLine();
            Console.WriteLine("Set K2FORMS_DEBUG=1 for exception details. Passwords must be supplied through manifest-named environment variables.");
        }
    }
}

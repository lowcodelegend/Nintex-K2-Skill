using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

namespace K2EnvironmentCli
{
    internal static class Cli
    {
        public const string Version = "0.12.0";

        public static int Run(string[] args)
        {
            if (args.Length == 0 || IsHelp(args[0])) { Help(); return 0; }
            var command = args[0].ToLowerInvariant();
            if (command == "version") { Console.WriteLine("k2env " + Version); return 0; }
            var options = Options.Parse(args.Skip(1).ToArray());
            var store = new ProfileStore(options.Get("root"));
            if (command == "list") return List(store, options);
            if (command == "discover") return Discover(store, options, false);
            if (command == "refresh") return Discover(store, options, true);
            if (command == "show") return Show(store, options);
            if (command == "validate") return Validate(store, options);
            if (command == "set-default") return SetDefault(store, options);
            if (command == "set-langflow") return SetLangflow(store, options);
            if (command == "bind-workflow-importer") return BindWorkflowImporter(store, options);
            if (command == "setup-workflow-importer") return SetupWorkflowImporter(store, options);
            if (command == "set-style-profile") return SetStyleProfile(store, options);
            if (command == "inspect-header") return InspectHeader(store, options);
            if (command == "inspect-framework") return InspectHeader(store, options);
            if (command == "set-common-header") return SetCommonHeader(store, options);
            if (command == "check-short-code") return CheckShortCode(store, options);
            if (command == "inspect-short-code") return InspectShortCode(store, options);
            if (command == "reserve-short-code") return ReserveShortCode(store, options);
            if (command == "list-short-codes") return ListShortCodes(store, options);
            if (command == "release-short-code") return ReleaseShortCode(store, options);
            throw new CliException("Unknown command: " + command);
        }

        private static int Discover(ProfileStore store, Options options, bool overwrite)
        {
            var name = options.Require("name");
            if (!overwrite && File.Exists(store.ProfilePath(name)))
                throw new CliException("Environment profile already exists: " + store.ProfilePath(name) + ". Use refresh to replace it.");
            EnvironmentProfile previous = null;
            if (overwrite && File.Exists(store.ProfilePath(name))) previous = store.Read(name);
            var langflowUrl = ResolveLangflowUrl(previous, options);
            var langflowFlowId = ResolveLangflowFlowId(previous, options, langflowUrl);
            var authentication = ResolveAuthentication(previous, options, name);
            var profile = Discovery.Discover(name, options.Get("install-dir"), options.Get("host"), options.Get("base-url"), langflowUrl, langflowFlowId, authentication);
            PreserveStyleProfileSelection(previous, profile);
            PreserveCommonHeaderSelection(previous, profile);
            PreserveSolutionCodeRegistrations(previous, profile);
            if (previous != null && previous.Capabilities != null &&
                string.Equals(previous.K2.Host, profile.K2.Host, StringComparison.OrdinalIgnoreCase) &&
                previous.K2.ManagementPort == profile.K2.ManagementPort)
                profile.Capabilities.WorkflowImporterSmartObjectId = previous.Capabilities.WorkflowImporterSmartObjectId;
            var validation = Validator.Validate(profile, store.ProfilePath(profile.Name));
            profile.LastValidatedUtc = validation.Valid ? validation.ValidatedUtc : null;
            if (options.IsJson) Console.WriteLine(PrettyJson.Serialize(new { profile = profile, validation = validation, persisted = validation.Valid }));
            else { WriteProfile(profile, store.ProfilePath(profile.Name), false); WriteValidation(validation, false); }
            if (!validation.Valid)
            {
                if (!options.IsJson) Console.WriteLine("Profile was not written because validation failed.");
                return 1;
            }
            store.Write(profile, overwrite);
            if (options.Has("default") || store.ReadIndex() == null) store.SetDefault(profile.Name);
            return 0;
        }

        private static K2Settings ResolveAuthentication(EnvironmentProfile previous, Options options, string name)
        {
            var prior = previous == null ? null : previous.K2;
            var integrated = ParseOptionalBoolean(options.Get("integrated"), "--integrated")
                ?? (prior == null ? (bool?)null : prior.IntegratedAuthentication)
                ?? true;
            var securityLabel = FirstNonEmpty(options.Get("security-label"), prior == null ? null : prior.SecurityLabel, "K2");
            var result = new K2Settings
            {
                IntegratedAuthentication = integrated,
                SecurityLabel = securityLabel
            };
            if (integrated) return result;

            result.Domain = FirstNonEmpty(options.Get("domain"), prior == null ? null : prior.Domain, null);
            result.UserName = FirstNonEmpty(options.Get("user-name"), prior == null ? null : prior.UserName, null);
            result.PasswordEnvironmentVariable = FirstNonEmpty(
                options.Get("password-environment-variable"),
                prior == null ? null : prior.PasswordEnvironmentVariable,
                "K2_DEPLOYMENT_PASSWORD");
            result.CredentialReference = FirstNonEmpty(
                options.Get("credential-reference"),
                prior == null ? null : prior.CredentialReference,
                ProfileStore.ValidateName(name));
            if (string.IsNullOrWhiteSpace(result.UserName))
                throw new CliException("Non-integrated K2 authentication requires --user-name. Use k2env.ps1 discovery to capture the deployment credential securely.");
            if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable(result.PasswordEnvironmentVariable)))
                throw new CliException("The K2 deployment password environment variable is not populated. Use k2env.ps1 so the protected credential is loaded for discovery.");
            return result;
        }

        private static bool? ParseOptionalBoolean(string value, string option)
        {
            if (string.IsNullOrWhiteSpace(value)) return null;
            bool parsed;
            if (!bool.TryParse(value, out parsed)) throw new CliException(option + " must be true or false.");
            return parsed;
        }

        private static string FirstNonEmpty(string first, string second, string fallback)
        {
            if (!string.IsNullOrWhiteSpace(first)) return first.Trim();
            if (!string.IsNullOrWhiteSpace(second)) return second.Trim();
            return fallback;
        }

        private static int Show(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            if (options.Has("summary")) WriteSummary(profile, store.ProfilePath(name), options.IsJson);
            else WriteProfile(profile, store.ProfilePath(name), options.IsJson);
            return 0;
        }

        private static int Validate(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            var result = Validator.Validate(profile, store.ProfilePath(name));
            if (result.Valid)
            {
                profile.LastValidatedUtc = result.ValidatedUtc;
                store.Write(profile, true);
            }
            WriteValidation(result, options.IsJson);
            return result.Valid ? 0 : 1;
        }

        private static int List(ProfileStore store, Options options)
        {
            var index = store.ReadIndex();
            var names = Directory.Exists(store.EnvironmentsRoot)
                ? Directory.GetFiles(store.EnvironmentsRoot, "*.json").Select(Path.GetFileNameWithoutExtension).OrderBy(x => x).ToArray()
                : new string[0];
            if (options.IsJson)
                Console.WriteLine(PrettyJson.Serialize(new { root = store.Root, defaultEnvironment = index == null ? null : index.DefaultEnvironment, environments = names }));
            else
            {
                Console.WriteLine("Profile root: " + store.Root);
                Console.WriteLine("Default: " + (index == null || string.IsNullOrWhiteSpace(index.DefaultEnvironment) ? "(none)" : index.DefaultEnvironment));
                if (names.Length == 0) Console.WriteLine("No K2 environment profiles found.");
                else foreach (var name in names) Console.WriteLine((index != null && name == index.DefaultEnvironment ? "* " : "  ") + name);
            }
            return 0;
        }

        private static int SetDefault(ProfileStore store, Options options)
        {
            var name = options.Require("name"); store.SetDefault(name);
            Console.WriteLine("Default K2 environment: " + name); return 0;
        }

        private static int BindWorkflowImporter(ProfileStore store, Options options)
        {
            Guid id;
            if (!options.Has("confirm") || !Guid.TryParse(options.Require("id"),out id) || id == Guid.Empty)
                throw new CliException("Use bind-workflow-importer --id GUID --confirm after a successful doctor check.");
            var profile = store.Read(store.ResolveName(options.Get("name")));
            if (profile.Capabilities == null) profile.Capabilities = new CapabilitySettings();
            var previous = profile.Capabilities.WorkflowImporterSmartObjectId;
            if (!string.IsNullOrWhiteSpace(previous) && !string.Equals(previous,id.ToString(),StringComparison.OrdinalIgnoreCase))
                throw new CliException("Another importer is already configured.");
            profile.Capabilities.WorkflowImporterSmartObjectId = id.ToString();
            store.Write(profile,true);
            Console.WriteLine("Bound existing Workflow Importer to environment: " + id);
            return 0;
        }

        private static int SetupWorkflowImporter(ProfileStore store, Options options)
        {
            if (!options.Has("confirm"))
                throw new CliException("setup-workflow-importer changes K2. Review the asset directory and rerun with --confirm.");
            var profile = store.Read(store.ResolveName(options.Get("name")));
            var importerId = WorkflowImporterSetup.Ensure(profile.K2, options.Require("assets-directory"));
            if (profile.Capabilities == null) profile.Capabilities = new CapabilitySettings();
            profile.Capabilities.WorkflowImporterSmartObjectId = importerId.ToString();
            store.Write(profile, true);
            Console.WriteLine("Workflow Importer SmartObject: " + importerId);
            return 0;
        }

        private static int SetLangflow(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            var explicitUrl = options.Get("langflow-url");
            var explicitFlowId = options.Get("langflow-flow-id");
            if (options.Has("no-langflow") == !string.IsNullOrWhiteSpace(explicitUrl))
                throw new CliException("Choose exactly one of --langflow-url URL or --no-langflow.");
            if (options.Has("no-langflow") && !string.IsNullOrWhiteSpace(explicitFlowId))
                throw new CliException("--no-langflow cannot be combined with --langflow-flow-id.");
            var previousCapability = profile.Capabilities == null ? null : profile.Capabilities.Langflow;
            var flowId = explicitFlowId;
            if (string.IsNullOrWhiteSpace(flowId) && previousCapability != null &&
                previousCapability.Configured &&
                SameBaseUrl(previousCapability.BaseUrl, explicitUrl))
                flowId = previousCapability.FlowId;
            if (string.IsNullOrWhiteSpace(flowId))
                flowId = Environment.GetEnvironmentVariable("LANGFLOW_FLOW_ID");
            if (profile.Capabilities == null) profile.Capabilities = new CapabilitySettings();
            profile.Capabilities.Langflow = CapabilityDiscovery.Probe(
                CapabilityDiscovery.Configure(options.Has("no-langflow") ? null : explicitUrl, flowId));
            store.Write(profile, true);
            if (options.IsJson)
                Console.WriteLine(PrettyJson.Serialize(new { environment = name, langflow = profile.Capabilities.Langflow }));
            else
                WriteLangflow(profile.Capabilities.Langflow);
            return 0;
        }

        private static string ResolveLangflowUrl(EnvironmentProfile previous, Options options)
        {
            if (options.Has("no-langflow"))
            {
                if (!string.IsNullOrWhiteSpace(options.Get("langflow-url")))
                    throw new CliException("--no-langflow cannot be combined with --langflow-url.");
                return null;
            }
            var explicitUrl = options.Get("langflow-url");
            if (!string.IsNullOrWhiteSpace(explicitUrl)) return explicitUrl;
            var previousCapability = previous == null || previous.Capabilities == null
                ? null
                : previous.Capabilities.Langflow;
            if (previousCapability != null && previousCapability.Configured &&
                !string.IsNullOrWhiteSpace(previousCapability.BaseUrl))
                return previousCapability.BaseUrl;
            return Environment.GetEnvironmentVariable("LANGFLOW_SERVER_URL");
        }

        private static string ResolveLangflowFlowId(EnvironmentProfile previous, Options options, string langflowUrl)
        {
            if (options.Has("no-langflow"))
            {
                if (!string.IsNullOrWhiteSpace(options.Get("langflow-flow-id")))
                    throw new CliException("--no-langflow cannot be combined with --langflow-flow-id.");
                return null;
            }
            var explicitFlowId = options.Get("langflow-flow-id");
            if (!string.IsNullOrWhiteSpace(explicitFlowId) && string.IsNullOrWhiteSpace(langflowUrl))
                throw new CliException("--langflow-flow-id requires a configured Langflow URL.");
            if (!string.IsNullOrWhiteSpace(explicitFlowId)) return explicitFlowId;
            var previousCapability = previous == null || previous.Capabilities == null
                ? null
                : previous.Capabilities.Langflow;
            if (previousCapability != null && previousCapability.Configured &&
                SameBaseUrl(previousCapability.BaseUrl, langflowUrl) &&
                !string.IsNullOrWhiteSpace(previousCapability.FlowId))
                return previousCapability.FlowId;
            return Environment.GetEnvironmentVariable("LANGFLOW_FLOW_ID");
        }

        private static bool SameBaseUrl(string left, string right)
        {
            return !string.IsNullOrWhiteSpace(left) &&
                !string.IsNullOrWhiteSpace(right) &&
                string.Equals(left.Trim().TrimEnd('/'), right.Trim().TrimEnd('/'), StringComparison.OrdinalIgnoreCase);
        }

        private static int CheckShortCode(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            var code = ShortCodeRegistry.NormalizeCode(options.Require("code"));
            var solution = ShortCodeRegistry.NormalizeSolutionName(code, options.Get("solution"), false);
            var observed = ResolveObservation(store, profile, code, options.Has("live"));
            var registration = ShortCodeRegistry.Find(profile, code);
            if (registration != null)
            {
                if (ShortCodeRegistry.SameSolution(registration, solution))
                {
                    Console.WriteLine("Short code " + code + " is reserved for this solution: " + registration.SolutionName + (observed == null ? "." : " (" + observed.ArtifactCount + " live/cached Form/View artifact(s), inventory " + (profile.ObservedSolutionCodesUtc ?? "age unknown") + ")."));
                    return 0;
                }
                throw new CliException("Short code " + code + " is already reserved for '" + registration.SolutionName + "' in environment '" + name + "'.");
            }
            if (observed != null)
                throw new CliException("Short code " + code + " is already visible on " + observed.ArtifactCount + " K2 Form/View artifact(s) in environment '" + name + "'. Adopt it explicitly only when continuing that existing solution.");
            Console.WriteLine("Short code " + code + " is available in environment '" + name + "'.");
            return 0;
        }

        private static int ReserveShortCode(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            var code = ShortCodeRegistry.NormalizeCode(options.Require("code"));
            var solution = ShortCodeRegistry.NormalizeSolutionName(code, options.Require("solution"), true);
            var registration = ShortCodeRegistry.Find(profile, code);
            if (options.Has("new-only"))
            {
                if (!options.Has("live") || options.Has("adopt-existing"))
                    throw new CliException("A new-only reservation requires live discovery and cannot adopt existing work.");
                if (registration != null)
                    throw new CliException("A new-only reservation cannot reuse a registered code. Inspect the previous project first.");
            }
            if (registration != null && !ShortCodeRegistry.SameSolution(registration, solution))
                throw new CliException("Short code " + code + " is already reserved for '" + registration.SolutionName + "' in environment '" + name + "'.");
            var observed = ResolveObservation(store, profile, code, options.Has("live"));
            if (registration == null && observed != null && !options.Has("adopt-existing"))
                throw new CliException("Short code " + code + " is already visible on " + observed.ArtifactCount + " K2 Form/View artifact(s). Use --adopt-existing only when '" + solution + "' is that existing solution.");
            var now = DateTime.UtcNow.ToString("o");
            if (registration == null)
            {
                registration = new SolutionCodeRegistration { Code = code, SolutionName = solution, RegisteredUtc = now };
                ShortCodeRegistry.Registrations(profile).Add(registration);
            }
            registration.SolutionName = solution;
            registration.RootCategoryPath = options.Get("root-category") ?? registration.RootCategoryPath;
            registration.ManifestPath = options.Get("manifest") == null ? registration.ManifestPath : ShortCodeRegistry.NormalizeOptionalPath(options.Get("manifest"));
            registration.UpdatedUtc = now;
            store.Write(profile, true);
            Console.WriteLine("Short code " + code + " reserved for '" + solution + "' in environment '" + name + "'" + (observed == null ? "." : " (existing K2 use adopted)."));
            return 0;
        }

        private static int InspectShortCode(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            var code = ShortCodeRegistry.NormalizeCode(options.Require("code"));
            var artifacts = Discovery.InspectSolutionCode(profile.K2, code);
            UpdateObservation(store, profile, code, artifacts);
            var registration = ShortCodeRegistry.Find(profile, code);
            if (options.IsJson)
            {
                Console.WriteLine(PrettyJson.Serialize(new { environment = name, code = code, capturedUtc = profile.ObservedSolutionCodesUtc, registration = registration, artifacts = artifacts }));
                return 0;
            }
            Console.WriteLine("Live short-code inventory: " + code + " in environment '" + name + "' (" + artifacts.Count + " artifact(s), captured " + profile.ObservedSolutionCodesUtc + ")");
            Console.WriteLine("  Reservation: " + (registration == null ? "(none)" : registration.SolutionName + (string.IsNullOrWhiteSpace(registration.RootCategoryPath) ? "" : " @ " + registration.RootCategoryPath)));
            foreach (var item in artifacts)
                Console.WriteLine("  " + item.Kind.ToUpperInvariant() + " " + item.Name + " @ " + item.CategoryPath + " (" + item.Guid + ", v" + item.Version + ", checkedOut=" + item.IsCheckedOut.ToString().ToLowerInvariant() + (item.IsCheckedOut ? ", owner=" + item.CheckedOutBy : "") + ")");
            return 0;
        }

        private static ObservedSolutionCode ResolveObservation(ProfileStore store, EnvironmentProfile profile, string code, bool live)
        {
            if (!live) return ShortCodeRegistry.FindObserved(profile, code);
            var artifacts = Discovery.InspectSolutionCode(profile.K2, code);
            UpdateObservation(store, profile, code, artifacts);
            return ShortCodeRegistry.FindObserved(profile, code);
        }

        private static void UpdateObservation(ProfileStore store, EnvironmentProfile profile, string code, List<LiveSolutionArtifact> artifacts)
        {
            var observations = ShortCodeRegistry.Observations(profile);
            var current = observations.FirstOrDefault(x => string.Equals(x.Code, code, StringComparison.OrdinalIgnoreCase));
            if (current != null) observations.Remove(current);
            if (artifacts.Count > 0)
            {
                observations.Add(new ObservedSolutionCode
                {
                    Code = code, ArtifactCount = artifacts.Count,
                    Samples = artifacts.Take(10).Select(x => x.Kind + ": " + (x.DisplayName ?? x.Name) + " @ " + (x.CategoryPath ?? "(no category)")).ToList()
                });
            }
            profile.ObservedSolutionCodesUtc = DateTime.UtcNow.ToString("o");
            store.Write(profile, true);
        }

        private static int ListShortCodes(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            var registrations = ShortCodeRegistry.Registrations(profile).OrderBy(x => x.Code).ToList();
            var observations = ShortCodeRegistry.Observations(profile).OrderBy(x => x.Code).ToList();
            if (options.IsJson)
            {
                Console.WriteLine(PrettyJson.Serialize(new { environment = name, reserved = registrations, observed = observations }));
                return 0;
            }
            Console.WriteLine("Solution short codes for environment '" + name + "':");
            if (registrations.Count == 0) Console.WriteLine("  Reserved: (none)");
            else foreach (var item in registrations) Console.WriteLine("  RESERVED " + item.Code + " - " + item.SolutionName + (string.IsNullOrWhiteSpace(item.RootCategoryPath) ? "" : " @ " + item.RootCategoryPath));
            var unclaimed = observations.Where(x => registrations.All(y => !string.Equals(y.Code, x.Code, StringComparison.OrdinalIgnoreCase))).ToList();
            if (unclaimed.Count == 0) Console.WriteLine("  Observed but unreserved: (none)");
            else foreach (var item in unclaimed) Console.WriteLine("  OBSERVED " + item.Code + " - " + item.ArtifactCount + " K2 Form/View artifact(s)");
            return 0;
        }

        private static int ReleaseShortCode(ProfileStore store, Options options)
        {
            if (!options.Has("confirm")) throw new CliException("release-short-code requires --confirm.");
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            var code = ShortCodeRegistry.NormalizeCode(options.Require("code"));
            var registration = ShortCodeRegistry.Find(profile, code);
            if (registration == null) throw new CliException("Short code " + code + " is not reserved in environment '" + name + "'.");
            var solution = ShortCodeRegistry.NormalizeSolutionName(code, options.Require("solution"), true);
            if (!ShortCodeRegistry.SameSolution(registration, solution))
                throw new CliException("Short code " + code + " belongs to '" + registration.SolutionName + "', not '" + solution + "'.");
            ShortCodeRegistry.Registrations(profile).Remove(registration);
            store.Write(profile, true);
            Console.WriteLine("Short code " + code + " reservation released for '" + solution + "'. Existing K2 artifacts may still keep the code observed and unavailable.");
            return 0;
        }

        private static int SetStyleProfile(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            if (profile.SmartForms == null || profile.SmartForms.StyleProfiles == null)
                throw new CliException("Profile has no discovered SmartForms style profiles. Run refresh first: " + name);
            if (options.Has("no-style-profile"))
            {
                if (!string.IsNullOrWhiteSpace(options.Get("style-profile"))) throw new CliException("Use either --style-profile or --no-style-profile, not both.");
                profile.SmartForms.StyleProfileSelection = "none";
                profile.SmartForms.DefaultStyleProfile = null;
            }
            else
            {
                var value = options.Require("style-profile");
                Guid guid;
                var matches = profile.SmartForms.StyleProfiles.Where(x =>
                    (Guid.TryParse(value, out guid) && x.Guid == guid) ||
                    string.Equals(x.Name, value, StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(x.DisplayName, value, StringComparison.OrdinalIgnoreCase)).ToList();
                if (matches.Count == 0) throw new CliException("Style profile not found: " + value + ". Available: " + string.Join(", ", profile.SmartForms.StyleProfiles.Select(x => x.DisplayName + " [" + x.Name + "]").ToArray()));
                if (matches.Count > 1) throw new CliException("Style profile selection is ambiguous; use its GUID: " + value);
                profile.SmartForms.StyleProfileSelection = "selected";
                profile.SmartForms.DefaultStyleProfile = matches[0];
            }
            store.Write(profile, true);
            Console.WriteLine("Default SmartForms style profile: " + (profile.SmartForms.DefaultStyleProfile == null ? "(none)" : profile.SmartForms.DefaultStyleProfile.DisplayName + " [" + profile.SmartForms.DefaultStyleProfile.Name + "]"));
            return 0;
        }

        private static void PreserveStyleProfileSelection(EnvironmentProfile previous, EnvironmentProfile current)
        {
            if (previous == null || previous.SmartForms == null || current.SmartForms == null) return;
            if (string.Equals(previous.SmartForms.StyleProfileSelection, "none", StringComparison.OrdinalIgnoreCase))
            {
                current.SmartForms.StyleProfileSelection = "none";
                return;
            }
            var selected = previous.SmartForms.DefaultStyleProfile;
            if (!string.Equals(previous.SmartForms.StyleProfileSelection, "selected", StringComparison.OrdinalIgnoreCase) || selected == null) return;
            var refreshed = current.SmartForms.StyleProfiles.FirstOrDefault(x => x.Guid == selected.Guid);
            if (refreshed == null) return;
            current.SmartForms.StyleProfileSelection = "selected";
            current.SmartForms.DefaultStyleProfile = refreshed;
        }

        private static int InspectHeader(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var matches = Discovery.InspectHeaders(store.Read(name).K2, options.Require("hint"));
            if (options.IsJson) Console.WriteLine(PrettyJson.Serialize(new { environment = name, matches = matches }));
            else
            {
                Console.WriteLine("Common framework view matches: " + matches.Count);
                foreach (var item in matches) WriteHeader(item, true);
            }
            return matches.Count == 0 ? 1 : 0;
        }

        private static int SetCommonHeader(ProfileStore store, Options options)
        {
            var name = store.ResolveName(options.Get("name"));
            var profile = store.Read(name);
            if (profile.SmartForms == null) throw new CliException("Profile has no SmartForms metadata. Run refresh first: " + name);
            if (options.Has("no-common-header"))
            {
                if (!string.IsNullOrWhiteSpace(options.Get("view"))) throw new CliException("Use either --view or --no-common-header, not both.");
                profile.SmartForms.CommonHeaderSelection = "none";
                profile.SmartForms.DefaultCommonHeader = null;
            }
            else
            {
                var value = options.Require("view");
                var matches = Discovery.InspectHeaders(profile.K2, value);
                var exact = matches.Where(x => string.Equals(x.Guid.ToString(), value, StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(x.Name, value, StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(x.DisplayName, value, StringComparison.OrdinalIgnoreCase)).ToList();
                if (exact.Count == 1) matches = exact;
                if (matches.Count == 0) throw new CliException("Header view not found: " + value + ". Run inspect-header with a broader --hint.");
                if (matches.Count > 1) throw new CliException("Header view selection is ambiguous; use its GUID. Matches: " + string.Join(", ", matches.Select(x => x.DisplayName + " [" + x.Name + "] " + x.Guid).ToArray()));
                var selected = matches[0];
                var initializeEvent = options.Get("initialize-event");
                if (string.IsNullOrWhiteSpace(initializeEvent))
                {
                    var init = selected.Events.FirstOrDefault(x => string.Equals(x.Type, "User", StringComparison.OrdinalIgnoreCase) &&
                        (string.Equals(x.Name, "Init", StringComparison.OrdinalIgnoreCase) || string.Equals(x.Name, "Initialize", StringComparison.OrdinalIgnoreCase)));
                    initializeEvent = init == null ? null : init.Name;
                }
                if (!string.IsNullOrWhiteSpace(initializeEvent) && !selected.Events.Any(x => string.Equals(x.Name, initializeEvent, StringComparison.OrdinalIgnoreCase) && string.Equals(x.Type, "User", StringComparison.OrdinalIgnoreCase)))
                    throw new CliException("Header view has no callable user initialization rule named '" + initializeEvent + "'. Available user rules: " + string.Join(", ", selected.Events.Where(x => string.Equals(x.Type, "User", StringComparison.OrdinalIgnoreCase)).Select(x => x.Name).ToArray()));
                var serverRules = options.GetAll("server-rule").ToList();
                foreach (var serverRule in serverRules)
                    if (!selected.Events.Any(x => string.Equals(x.Name, serverRule, StringComparison.OrdinalIgnoreCase) && string.Equals(x.Type, "User", StringComparison.OrdinalIgnoreCase)))
                        throw new CliException("Header view has no callable user server rule named '" + serverRule + "'. Available user rules: " + string.Join(", ", selected.Events.Where(x => string.Equals(x.Type, "User", StringComparison.OrdinalIgnoreCase)).Select(x => x.Name).ToArray()));
                if (serverRules.Distinct(StringComparer.OrdinalIgnoreCase).Count() != serverRules.Count)
                    throw new CliException("Duplicate --server-rule values are not allowed.");
                var parameters = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                foreach (var assignment in options.GetAll("parameter"))
                {
                    var separator = assignment.IndexOf('=');
                    if (separator < 1) throw new CliException("--parameter must use NAME=VALUE: " + assignment);
                    var parameterName = assignment.Substring(0, separator).Trim();
                    var parameterValue = assignment.Substring(separator + 1);
                    if (!selected.Parameters.Any(x => string.Equals(x.Name, parameterName, StringComparison.OrdinalIgnoreCase)))
                        throw new CliException("Header view has no parameter named '" + parameterName + "'. Available: " + string.Join(", ", selected.Parameters.Select(x => x.Name).ToArray()));
                    parameters[parameterName] = parameterValue;
                }
                var transfers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                foreach (var assignment in options.GetAll("control-transfer"))
                {
                    var separator = assignment.IndexOf('=');
                    if (separator < 1) throw new CliException("--control-transfer must use CONTROL=VALUE: " + assignment);
                    var controlName = assignment.Substring(0, separator).Trim();
                    var controlValue = assignment.Substring(separator + 1);
                    if (!selected.Controls.Any(x => string.Equals(x.Name, controlName, StringComparison.OrdinalIgnoreCase) || string.Equals(x.DisplayName, controlName, StringComparison.OrdinalIgnoreCase)))
                        throw new CliException("Header view has no control named '" + controlName + "'. Available: " + string.Join(", ", selected.Controls.Select(x => x.Name).ToArray()));
                    transfers[controlName] = controlValue;
                }
                bool? isCollapsible = null;
                var collapsibleValue = options.Get("collapsible");
                if (!string.IsNullOrWhiteSpace(collapsibleValue))
                {
                    bool parsedCollapsible;
                    if (!bool.TryParse(collapsibleValue, out parsedCollapsible)) throw new CliException("--collapsible must be true or false.");
                    isCollapsible = parsedCollapsible;
                }
                var serverLoadOrder = options.Get("server-load-order") ?? "transfers-then-rules";
                if (!string.Equals(serverLoadOrder, "transfers-then-rules", StringComparison.OrdinalIgnoreCase) &&
                    !string.Equals(serverLoadOrder, "rules-then-transfers", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("--server-load-order must be transfers-then-rules or rules-then-transfers.");
                CommonFooterSettings footer = null;
                var footerValue = options.Get("footer");
                if (!string.IsNullOrWhiteSpace(footerValue))
                {
                    var footerMatches = Discovery.InspectHeaders(profile.K2, footerValue);
                    var footerExact = footerMatches.Where(x => string.Equals(x.Guid.ToString(), footerValue, StringComparison.OrdinalIgnoreCase) ||
                        string.Equals(x.Name, footerValue, StringComparison.OrdinalIgnoreCase) || string.Equals(x.DisplayName, footerValue, StringComparison.OrdinalIgnoreCase)).ToList();
                    if (footerExact.Count == 1) footerMatches = footerExact;
                    if (footerMatches.Count == 0) throw new CliException("Common footer view not found: " + footerValue + ". Run inspect-framework with a broader --hint.");
                    if (footerMatches.Count > 1) throw new CliException("Common footer selection is ambiguous; use its GUID.");
                    var selectedFooter = footerMatches[0];
                    footer = new CommonFooterSettings
                    {
                        ViewGuid = selectedFooter.Guid, ViewName = selectedFooter.Name, ViewDisplayName = selectedFooter.DisplayName,
                        CategoryPath = selectedFooter.CategoryPath, ViewVersion = selectedFooter.Version,
                        Title = options.Get("footer-title") ?? string.Empty, Inspection = selectedFooter
                    };
                }
                profile.SmartForms.CommonHeaderSelection = "selected";
                profile.SmartForms.DefaultCommonHeader = new CommonHeaderSettings
                {
                    ViewGuid = selected.Guid, ViewName = selected.Name, ViewDisplayName = selected.DisplayName,
                    CategoryPath = selected.CategoryPath, ViewVersion = selected.Version,
                    Title = options.Get("title") ?? string.Empty, InstanceName = options.Get("instance-name"), IsCollapsible = isCollapsible,
                    InitializeEvent = initializeEvent, ServerRules = serverRules,
                    ServerRulesBeforeControlTransfers = string.Equals(serverLoadOrder, "rules-then-transfers", StringComparison.OrdinalIgnoreCase),
                    Parameters = parameters, ServerLoadControlTransfers = transfers,
                    Footer = footer, Inspection = selected
                };
            }
            store.Write(profile, true);
            var header = profile.SmartForms.DefaultCommonHeader;
            Console.WriteLine("Default SmartForms common header: " + (header == null ? "(none)" : header.ViewDisplayName + " [" + header.ViewName + "]"));
            if (header != null) Console.WriteLine("  Instance: name=" + (header.InstanceName ?? "(generated)") + ", title='" + (header.Title ?? string.Empty) + "', collapsible=" + (header.IsCollapsible.HasValue ? header.IsCollapsible.Value.ToString().ToLowerInvariant() : "generated") + "; initialize event: " + (header.InitializeEvent ?? "(none)") + "; server rules: " + (header.ServerRules == null || header.ServerRules.Count == 0 ? "(none)" : string.Join(", ", header.ServerRules.ToArray())) + "; server-load order: " + (header.ServerRulesBeforeControlTransfers ? "rules-then-transfers" : "transfers-then-rules") + "; parameters: " + string.Join(", ", header.Parameters.Select(x => x.Key + "=" + x.Value).ToArray()) + "; server-load transfers: " + string.Join(", ", (header.ServerLoadControlTransfers ?? new Dictionary<string, string>()).Select(x => x.Key + "=" + x.Value).ToArray()) + "; footer: " + (header.Footer == null ? "(none)" : header.Footer.ViewName));
            return 0;
        }

        private static void PreserveCommonHeaderSelection(EnvironmentProfile previous, EnvironmentProfile current)
        {
            if (previous == null || previous.SmartForms == null || current.SmartForms == null) return;
            if (string.Equals(previous.SmartForms.CommonHeaderSelection, "none", StringComparison.OrdinalIgnoreCase))
            {
                current.SmartForms.CommonHeaderSelection = "none";
                return;
            }
            var selected = previous.SmartForms.DefaultCommonHeader;
            if (!string.Equals(previous.SmartForms.CommonHeaderSelection, "selected", StringComparison.OrdinalIgnoreCase) || selected == null) return;
            var refreshed = current.SmartForms.HeaderViewCandidates == null ? null : current.SmartForms.HeaderViewCandidates.FirstOrDefault(x => x.Guid == selected.ViewGuid);
            if (refreshed == null)
            {
                var live = Discovery.InspectHeaders(current.K2, selected.ViewGuid.ToString());
                refreshed = live.Count == 1 ? live[0] : null;
                if (refreshed != null && current.SmartForms.HeaderViewCandidates != null) current.SmartForms.HeaderViewCandidates.Add(refreshed);
            }
            if (refreshed == null) return;
            CommonFooterSettings footer = null;
            if (selected.Footer != null)
            {
                var liveFooter = Discovery.InspectHeaders(current.K2, selected.Footer.ViewGuid.ToString());
                var refreshedFooter = liveFooter.Count == 1 ? liveFooter[0] : null;
                if (refreshedFooter == null) return;
                if (current.SmartForms.HeaderViewCandidates != null && !current.SmartForms.HeaderViewCandidates.Any(x => x.Guid == refreshedFooter.Guid)) current.SmartForms.HeaderViewCandidates.Add(refreshedFooter);
                footer = new CommonFooterSettings
                {
                    ViewGuid = refreshedFooter.Guid, ViewName = refreshedFooter.Name, ViewDisplayName = refreshedFooter.DisplayName,
                    CategoryPath = refreshedFooter.CategoryPath, ViewVersion = refreshedFooter.Version,
                    Title = selected.Footer.Title, Inspection = refreshedFooter
                };
            }
            current.SmartForms.CommonHeaderSelection = "selected";
            current.SmartForms.DefaultCommonHeader = new CommonHeaderSettings
            {
                ViewGuid = refreshed.Guid, ViewName = refreshed.Name, ViewDisplayName = refreshed.DisplayName,
                CategoryPath = refreshed.CategoryPath, ViewVersion = refreshed.Version,
                Title = selected.Title, InstanceName = selected.InstanceName, IsCollapsible = selected.IsCollapsible,
                InitializeEvent = selected.InitializeEvent,
                ServerRules = selected.ServerRules ?? new List<string>(),
                ServerRulesBeforeControlTransfers = selected.ServerRulesBeforeControlTransfers,
                Parameters = selected.Parameters ?? new Dictionary<string, string>(),
                ServerLoadControlTransfers = selected.ServerLoadControlTransfers ?? new Dictionary<string, string>(),
                Footer = footer, Inspection = refreshed
            };
        }

        private static void PreserveSolutionCodeRegistrations(EnvironmentProfile previous, EnvironmentProfile current)
        {
            current.SolutionCodes = previous == null || previous.SolutionCodes == null
                ? new List<SolutionCodeRegistration>()
                : previous.SolutionCodes;
        }

        private static void WriteProfile(EnvironmentProfile profile, string path, bool json)
        {
            if (json) { Console.WriteLine(PrettyJson.Serialize(profile)); return; }
            Console.WriteLine("K2 environment: " + profile.Name);
            Console.WriteLine("Profile: " + path);
            Console.WriteLine("K2: " + profile.K2.Host + ":" + profile.K2.ManagementPort + " (" +
                (profile.K2.IntegratedAuthentication ? "integrated" : "credential, user=" + profile.K2.SecurityLabel + ":" + profile.K2.UserName) +
                ", label=" + profile.K2.SecurityLabel + ")");
            Console.WriteLine("Version: " + profile.K2.Version);
            Console.WriteLine("Install: " + profile.K2.InstallDirectory);
            Console.WriteLine("Designer: " + profile.Urls.Designer);
            Console.WriteLine("Runtime: " + profile.Urls.Runtime);
            WriteLangflow(profile.Capabilities == null ? null : profile.Capabilities.Langflow);
            if (profile.SmartForms != null)
            {
                Console.WriteLine("Themes: " + string.Join(", ", (profile.SmartForms.Themes ?? new List<string>()).ToArray()));
                Console.WriteLine("Style profiles:");
                foreach (var item in profile.SmartForms.StyleProfiles ?? new List<StyleProfileSettings>())
                    Console.WriteLine("  " + item.DisplayName + " [" + item.Name + "] - " + item.CategoryPath + " (" + item.Guid + ")");
                var selected = profile.SmartForms.DefaultStyleProfile;
                Console.WriteLine("Default style profile: " + (profile.SmartForms.StyleProfileSelection == "unselected" ? "(selection required)" : selected == null ? "(none)" : selected.DisplayName + " [" + selected.Name + "]"));
                Console.WriteLine("Header-view candidates:");
                foreach (var item in profile.SmartForms.HeaderViewCandidates ?? new List<HeaderViewCandidate>()) WriteHeader(item, false);
                var header = profile.SmartForms.DefaultCommonHeader;
                Console.WriteLine("Default common header: " + (profile.SmartForms.CommonHeaderSelection == "unselected" ? "(selection required)" : header == null ? "(none)" : header.ViewDisplayName + " [" + header.ViewName + "]"));
            }
        }

        private static void WriteSummary(EnvironmentProfile profile, string path, bool json)
        {
            var style = profile.SmartForms == null ? null : profile.SmartForms.DefaultStyleProfile;
            var header = profile.SmartForms == null ? null : profile.SmartForms.DefaultCommonHeader;
            var langflow = profile.Capabilities == null ? null : profile.Capabilities.Langflow;
            var summary = new
            {
                name = profile.Name,
                profilePath = path,
                lastValidatedUtc = profile.LastValidatedUtc,
                k2 = new
                {
                    profile.K2.Host, profile.K2.ManagementPort, profile.K2.WorkflowPort, profile.K2.DesignerHost,
                    profile.K2.SecurityLabel, profile.K2.IntegratedAuthentication, profile.K2.Domain,
                    profile.K2.UserName, profile.K2.PasswordEnvironmentVariable, profile.K2.CredentialReference,
                    profile.K2.Version
                },
                urls = profile.Urls,
                capabilities = new
                {
                    workflowImporterSmartObjectId = profile.Capabilities == null ? null : profile.Capabilities.WorkflowImporterSmartObjectId,
                    langflow = langflow == null ? null : new
                    {
                        configured = langflow.Configured,
                        available = langflow.Available,
                        baseUrl = langflow.BaseUrl,
                        healthUrl = langflow.HealthUrl,
                        httpStatus = langflow.HttpStatus,
                        version = langflow.Version,
                        flowId = langflow.FlowId,
                        flowName = langflow.FlowName,
                        chatInputComponentId = langflow.ChatInputComponentId,
                        readFileComponentId = langflow.ReadFileComponentId,
                        features = langflow.Features == null ? null : new
                        {
                            commandPortal = langflow.Features.CommandPortal,
                            sessionHistory = langflow.Features.SessionHistory,
                            streaming = langflow.Features.Streaming,
                            imageAttachments = langflow.Features.ImageAttachments,
                            documentAttachments = langflow.Features.DocumentAttachments,
                            caseMcpTools = langflow.Features.CaseMcpTools
                        },
                        checkedUtc = langflow.CheckedUtc,
                        message = langflow.Message
                    }
                },
                styleProfileSelection = profile.SmartForms == null ? null : profile.SmartForms.StyleProfileSelection,
                styleProfile = style == null ? null : new { style.Guid, style.Name, style.DisplayName, style.CategoryPath },
                commonHeaderSelection = profile.SmartForms == null ? null : profile.SmartForms.CommonHeaderSelection,
                commonHeader = header == null ? null : new
                {
                    header.ViewGuid, header.ViewName, header.ViewDisplayName, header.CategoryPath, header.InstanceName,
                    header.Title, header.IsCollapsible, header.ServerRules, header.ServerRulesBeforeControlTransfers,
                    header.ServerLoadControlTransfers,
                    footer = header.Footer == null ? null : new { header.Footer.ViewGuid, header.Footer.ViewName, header.Footer.ViewDisplayName, header.Footer.CategoryPath, header.Footer.Title }
                },
                shortCodeInventoryUtc = profile.ObservedSolutionCodesUtc,
                reservedShortCodes = ShortCodeRegistry.Registrations(profile).Select(x => new { x.Code, x.SolutionName, x.RootCategoryPath }).ToList()
            };
            if (json) { Console.WriteLine(PrettyJson.Serialize(summary)); return; }
            Console.WriteLine("K2 environment: " + profile.Name + " (validated " + (profile.LastValidatedUtc ?? "never") + ")");
            Console.WriteLine("K2: " + profile.K2.Host + ":" + profile.K2.ManagementPort + ", version " + profile.K2.Version);
            Console.WriteLine("Designer: " + profile.Urls.Designer);
            Console.WriteLine("Runtime: " + profile.Urls.Runtime);
            WriteLangflow(profile.Capabilities == null ? null : profile.Capabilities.Langflow);
            Console.WriteLine("Style profile: " + (style == null ? "(none)" : style.DisplayName + " [" + style.Name + "]"));
            Console.WriteLine("Common framework: " + (header == null ? "(none)" : header.ViewDisplayName + " [" + header.ViewName + "]" + (header.Footer == null ? "" : " + " + header.Footer.ViewDisplayName)));
            Console.WriteLine("Short-code inventory: " + (profile.ObservedSolutionCodesUtc ?? "unknown") + "; reservations=" + ShortCodeRegistry.Registrations(profile).Count);
        }

        private static void WriteLangflow(LangflowCapability capability)
        {
            if (capability == null || !capability.Configured)
            {
                Console.WriteLine("Langflow: unavailable (not configured)");
                return;
            }
            Console.WriteLine("Langflow: " + (capability.Available ? "available" : "unavailable") +
                " @ " + capability.BaseUrl +
                (string.IsNullOrWhiteSpace(capability.Version) ? "" : " (v" + capability.Version + ")") +
                (string.IsNullOrWhiteSpace(capability.CheckedUtc) ? "" : ", checked " + capability.CheckedUtc));
            if (!string.IsNullOrWhiteSpace(capability.FlowId))
            {
                Console.WriteLine("  Flow: " + (string.IsNullOrWhiteSpace(capability.FlowName) ? capability.FlowId : capability.FlowName + " (" + capability.FlowId + ")"));
                var features = capability.Features ?? new LangflowFeatureSet();
                Console.WriteLine("  Features: command portal=" + features.CommandPortal.ToString().ToLowerInvariant() +
                    ", sessions=" + features.SessionHistory.ToString().ToLowerInvariant() +
                    ", streaming=" + features.Streaming.ToString().ToLowerInvariant() +
                    ", images=" + features.ImageAttachments.ToString().ToLowerInvariant() +
                    ", documents=" + features.DocumentAttachments.ToString().ToLowerInvariant() +
                    ", case MCP=" + features.CaseMcpTools.ToString().ToLowerInvariant());
            }
        }

        private static void WriteHeader(HeaderViewCandidate item, bool detailed)
        {
            Console.WriteLine("  " + item.DisplayName + " [" + item.Name + "] - " + item.CategoryPath + " (" + item.Guid + ", v" + item.Version + ", " + item.ConsumerFormCount + " consumer form(s))");
            Console.WriteLine("    parameters: " + (item.Parameters.Count == 0 ? "(none)" : string.Join(", ", item.Parameters.Select(x => x.Name + ":" + x.DataType + (string.IsNullOrEmpty(x.DefaultValue) ? "" : "=" + x.DefaultValue)).ToArray())));
            Console.WriteLine("    view events: " + (item.Events.Count == 0 ? "(none)" : string.Join(", ", item.Events.Select(x => x.Name + " [" + x.Type + ", " + x.ActionCount + " action(s)]").ToArray())));
            Console.WriteLine("    controls: " + (item.Controls == null || item.Controls.Count == 0 ? "(none)" : string.Join(", ", item.Controls.Select(x => x.Name + ":" + x.Type).ToArray())));
            if (!detailed) return;
            foreach (var consumer in item.Consumers)
                Console.WriteLine("    consumer: " + consumer.FormDisplayName + " [" + consumer.FormName + "] - " + consumer.CategoryPath + "; mappings=" +
                    (consumer.InitializeBindings.Count == 0 ? "(none)" : string.Join(", ", consumer.InitializeBindings.Select(x => x.TargetParameter + "<-" + x.SourceType + ":" + (x.SourceName ?? x.Value ?? "")).ToArray())));
        }

        private static void WriteValidation(ValidationResult result, bool json)
        {
            if (json) { Console.WriteLine(PrettyJson.Serialize(result)); return; }
            Console.WriteLine("Validation: " + (result.Valid ? "passed" : "failed"));
            foreach (var check in result.Checks) Console.WriteLine("  " + check.Status.ToUpperInvariant() + " " + check.Name + ": " + check.Message);
        }

        private static bool IsHelp(string value) { return value == "help" || value == "--help" || value == "-h" || value == "/?"; }
        private static void Help()
        {
            Console.WriteLine("k2env " + Version + " - durable K2 Five environment profiles");
            Console.WriteLine("Commands:");
            Console.WriteLine("  discover --name NAME [--default] [--install-dir PATH] [--host HOST] [--base-url URL] [--integrated true|false] [--security-label LABEL] [--user-name USER] [--password-environment-variable NAME] [--credential-reference NAME] [--langflow-url URL [--langflow-flow-id GUID] | --no-langflow]");
            Console.WriteLine("  refresh  --name NAME [same connection options as discover]");
            Console.WriteLine("  show [--name NAME] [--summary] [--output json]");
            Console.WriteLine("  validate [--name NAME] [--output json]");
            Console.WriteLine("  list [--output json]");
            Console.WriteLine("  set-default --name NAME");
            Console.WriteLine("  bind-workflow-importer [--name NAME] --id GUID --confirm");
            Console.WriteLine("  setup-workflow-importer [--name NAME] --assets-directory PATH --confirm");
            Console.WriteLine("  set-langflow [--name NAME] (--langflow-url URL [--langflow-flow-id GUID] | --no-langflow) [--output json]");
            Console.WriteLine("  set-style-profile [--name NAME] (--style-profile NAME_OR_GUID | --no-style-profile)");
            Console.WriteLine("  inspect-header [--name NAME] --hint TEXT [--output json]");
            Console.WriteLine("  inspect-framework [--name NAME] --hint TEXT [--output json]");
            Console.WriteLine("  set-common-header [--name NAME] (--view NAME_OR_GUID [--footer NAME_OR_GUID] [--instance-name TEXT] [--title TEXT] [--collapsible true|false] [--initialize-event EVENT] [--server-rule EVENT ...] [--server-load-order transfers-then-rules|rules-then-transfers] [--footer-title TEXT] [--parameter NAME=VALUE ...] [--control-transfer CONTROL=VALUE ...] | --no-common-header)");
            Console.WriteLine("  check-short-code [--name NAME] --code ABC [--solution 'ABC.Solution Name'] [--live]");
            Console.WriteLine("  inspect-short-code [--name NAME] --code ABC [--output json]");
            Console.WriteLine("  reserve-short-code [--name NAME] --code ABC --solution 'ABC.Solution Name' [--root-category PATH] [--manifest PATH] [--adopt-existing] [--live] [--new-only]");
            Console.WriteLine("  list-short-codes [--name NAME] [--output json]");
            Console.WriteLine("  release-short-code [--name NAME] --code ABC --solution 'ABC.Solution Name' --confirm");
            Console.WriteLine("Common: --root PATH overrides the default %CODEX_HOME%\\k2 store.");
        }
    }

    internal sealed class Options
    {
        private readonly Dictionary<string, List<string>> _values = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
        private readonly HashSet<string> _switches = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        public bool IsJson { get { return string.Equals(Get("output"), "json", StringComparison.OrdinalIgnoreCase); } }
        public string Get(string name) { List<string> values; return _values.TryGetValue(name, out values) && values.Count > 0 ? values[values.Count - 1] : null; }
        public IEnumerable<string> GetAll(string name) { List<string> values; return _values.TryGetValue(name, out values) ? values : Enumerable.Empty<string>(); }
        public bool Has(string name) { return _switches.Contains(name); }
        public string Require(string name) { var value = Get(name); if (string.IsNullOrWhiteSpace(value)) throw new CliException("--" + name + " is required."); return value; }

        public static Options Parse(string[] args)
        {
            var result = new Options();
            for (var i = 0; i < args.Length; i++)
            {
                var token = args[i];
                if (!token.StartsWith("--")) throw new CliException("Unexpected argument: " + token);
                var name = token.Substring(2);
                if (name == "default" || name == "no-style-profile" || name == "no-common-header" || name == "no-langflow" || name == "adopt-existing" || name == "new-only" || name == "confirm" || name == "summary" || name == "live") { result._switches.Add(name); continue; }
                if (i + 1 >= args.Length || args[i + 1].StartsWith("--")) throw new CliException("Missing value for --" + name + ".");
                List<string> values;
                if (!result._values.TryGetValue(name, out values)) { values = new List<string>(); result._values[name] = values; }
                values.Add(args[++i]);
            }
            var output = result.Get("output");
            if (output != null && output != "text" && output != "json") throw new CliException("--output must be text or json.");
            return result;
        }
    }
}

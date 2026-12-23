using System;
using System.Collections.Generic;
using System.IO;

namespace K2WebComponentCli
{
    internal sealed class CliException : Exception
    {
        public CliException(string message) : base(message) { }
    }

    internal sealed class Options
    {
        public string Command;
        public string Host = "localhost";
        public int Port = 5555;
        public bool Integrated = true;
        public string SecurityLabel = "K2";
        public string Domain;
        public string UserName;
        public string PasswordEnvironmentVariable;
        public string Package;
        public string Backup;
        public string Tag;
        public Guid? ExpectedId;
        public Guid? LinkedProfile;
        public bool Confirm;
    }

    internal static class Program
    {
        private const string Version = "0.10.0";

        public static int Main(string[] args)
        {
            RuntimeAssemblyResolver.Install();
            try
            {
                var options = Parse(args);
                if (options.Command == "version") { Console.WriteLine("k2controls " + Version); return 0; }
                if (options.Command == "help") { PrintHelp(); return 0; }
                var manager = new ControlManager(options);
                switch (options.Command)
                {
                    case "check-package":
                        Require(options.Package, "--package");
                        Require(options.Tag, "--tag");
                        PackageValidation.ReadValidated(Path.GetFullPath(options.Package), options.Tag);
                        Console.WriteLine("Control package validated offline: " + options.Tag);
                        break;
                    case "doctor": manager.Doctor(); break;
                    case "list": manager.List(); break;
                    case "inspect": Require(options.Tag,"--tag"); manager.Inspect(options.Tag); break;
                    case "backup": Require(options.Tag, "--tag"); manager.Backup(options.Tag); break;
                    case "deploy":
                        Require(options.Package, "--package");
                        Require(options.Tag, "--tag");
                        if (!options.Confirm) throw new CliException("deploy changes K2 registration; pass --confirm.");
                        manager.Deploy(Path.GetFullPath(options.Package), options.Tag);
                        break;
                    case "verify": Require(options.Tag, "--tag"); manager.Verify(options.Tag); break;
                    case "check-removal":
                        Require(options.Tag, "--tag");
                        if (!options.ExpectedId.HasValue) throw new CliException("Specify the exact --expected-id to check removal.");
                        manager.CheckRemoval(options.Tag);
                        break;
                    case "cleanup":
                        Require(options.Tag, "--tag");
                        if (!options.ExpectedId.HasValue) throw new CliException("Inspect first and specify the exact --expected-id for cleanup.");
                        if (!options.Confirm) throw new CliException("cleanup deletes a registered control; pass --confirm.");
                        manager.Cleanup(options.Tag);
                        break;
                    default: throw new CliException("Unknown command '" + options.Command + "'. Run k2controls help.");
                }
                return 0;
            }
            catch (CliException ex) { Console.Error.WriteLine("ERROR: " + ex.Message); return 2; }
            catch (Exception ex)
            {
                Console.Error.WriteLine("ERROR: " + ex.Message);
                if (Environment.GetEnvironmentVariable("K2CONTROLS_DEBUG") == "1") Console.Error.WriteLine(ex);
                return 1;
            }
        }

        private static Options Parse(string[] args)
        {
            var result = new Options();
            result.Command = args.Length == 0 ? "help" : args[0].Trim().ToLowerInvariant();
            var flags = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "--integrated", "--confirm" };
            for (var i = 1; i < args.Length; i++)
            {
                var key = args[i];
                if (flags.Contains(key))
                {
                    if (key == "--integrated") result.Integrated = true;
                    if (key == "--confirm") result.Confirm = true;
                    continue;
                }
                if (!key.StartsWith("--", StringComparison.Ordinal) || i + 1 >= args.Length)
                    throw new CliException("Expected --name value, received '" + key + "'.");
                var value = args[++i];
                switch (key.ToLowerInvariant())
                {
                    case "--host": result.Host = value; break;
                    case "--port": int port; if (!int.TryParse(value, out port)) throw new CliException("--port must be an integer."); result.Port = port; break;
                    case "--security-label": result.SecurityLabel = value; break;
                    case "--domain": result.Domain = value; break;
                    case "--user": result.UserName = value; result.Integrated = false; break;
                    case "--password-env": result.PasswordEnvironmentVariable = value; result.Integrated = false; break;
                    case "--package": result.Package = value; break;
                    case "--backup": result.Backup = value; break;
                    case "--expected-id":
                        Guid controlId;
                        if (!Guid.TryParse(value, out controlId) || controlId == Guid.Empty) throw new CliException("Expected an exact control GUID.");
                        result.ExpectedId = controlId;
                        break;
                    case "--linked-profile":
                        Guid profileId;
                        if (!Guid.TryParse(value, out profileId) || profileId == Guid.Empty) throw new CliException("Expected an exact Style Profile GUID.");
                        result.LinkedProfile = profileId;
                        break;
                    case "--tag": result.Tag = value; break;
                    default: throw new CliException("Unknown option '" + key + "'.");
                }
            }
            if (result.LinkedProfile.HasValue && (result.Command != "deploy" || !result.ExpectedId.HasValue))
                throw new CliException("Use --linked-profile only to deploy a revision with --expected-id.");
            if (result.Port < 1 || result.Port > 65535) throw new CliException("--port must be between 1 and 65535.");
            return result;
        }

        private static void Require(string value, string option)
        {
            if (string.IsNullOrWhiteSpace(value)) throw new CliException("Specify " + option + ".");
        }

        private static void PrintHelp()
        {
            Console.WriteLine("k2controls " + Version);
            Console.WriteLine("Modern K2 5.9+ Web Component control registration.");
            Console.WriteLine("Offline: check-package --package control.zip --tag element-name");
            Console.WriteLine("Read: doctor | list | inspect --tag TAG | verify --tag TAG [--package control.zip] | backup --tag TAG [--backup new.zip]");
            Console.WriteLine("Read only: check-removal --tag TAG --expected-id GUID");
            Console.WriteLine("Register: deploy --package control.zip --tag TAG [--expected-id GUID [--linked-profile GUID]] [--backup new.zip] --confirm");
            Console.WriteLine("Delete: cleanup --tag TAG --expected-id GUID [--backup new.zip] --confirm");
            Console.WriteLine("Updates and deletes save the current ZIP and checksum automatically.");
            Console.WriteLine("Connection: --host localhost --port 5555 --integrated");
            Console.WriteLine("Non-integrated: --security-label K2 --domain DOMAIN --user name --password-env ENV_NAME");
        }
    }
}

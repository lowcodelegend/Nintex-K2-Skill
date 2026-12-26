using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace K2SqlCli
{
    public sealed class DeploymentManifest
    {
        public string DataAccessManifest { get; set; }
        public int? SchemaVersion { get; set; }
        [ManifestField(Required=true)] public string Name { get; set; }
        public ApplicationOptions Application { get; set; }
        [ManifestField(Required=true)] public DatabaseOptions Database { get; set; }
        [ManifestField(Required=true)] public K2Options K2 { get; set; }
        public List<ApprovalMatrixDefinition> ApprovalMatrices { get; set; }
        public List<MasterDetailDefinition> MasterDetails { get; set; }
        public List<FormConstraintDefinition> FormConstraints { get; set; }
        public VerificationOptions Verification { get; set; }

        public DeploymentManifest()
        {
            Application = new ApplicationOptions();
            Database = new DatabaseOptions();
            K2 = new K2Options();
            ApprovalMatrices = new List<ApprovalMatrixDefinition>();
            MasterDetails = new List<MasterDetailDefinition>();
            FormConstraints = new List<FormConstraintDefinition>();
            Verification = new VerificationOptions();
        }

        public static DeploymentManifest Load(string path)
        {
            if (string.IsNullOrWhiteSpace(path))
            {
                throw new CliException("Specify --manifest <path>.");
            }
            var fullPath = Path.GetFullPath(path);
            if (!File.Exists(fullPath))
            {
                throw new CliException("Manifest not found: " + fullPath);
            }
            var serializer = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
            DeploymentManifest manifest;
            try
            {
                manifest = serializer.Deserialize<DeploymentManifest>(File.ReadAllText(fullPath));
            }
            catch (Exception ex)
            {
                throw new CliException("Invalid manifest JSON: " + ManifestErrors.Explain(File.ReadAllText(fullPath), typeof(DeploymentManifest), ex));
            }
            if (manifest == null)
            {
                throw new CliException("Manifest is empty.");
            }
            manifest.ManifestPath = fullPath;
            manifest.NormalizeAndValidate();
            NativeRoleMethod.Validate(manifest);
            return manifest;
        }

        [ScriptIgnore]
        public string ManifestPath { get; private set; }

        [ScriptIgnore]
        public string BaseDirectory { get { return Path.GetDirectoryName(ManifestPath); } }

        private void NormalizeAndValidate()
        {
            if (Application == null) Application = new ApplicationOptions();
            if (Database == null) Database = new DatabaseOptions();
            if (K2 == null) K2 = new K2Options();
            if (ApprovalMatrices == null) ApprovalMatrices = new List<ApprovalMatrixDefinition>();
            if (MasterDetails == null) MasterDetails = new List<MasterDetailDefinition>();
            if (FormConstraints == null) FormConstraints = new List<FormConstraintDefinition>();
            if (Verification == null) Verification = new VerificationOptions();
            if (K2.ServiceInstance == null) K2.ServiceInstance = new ServiceInstanceOptions();
            if (K2.SmartObjects == null) K2.SmartObjects = new SmartObjectGenerationOptions();
            if (K2.SmartObjects.PropertyTypeOverrides == null) K2.SmartObjects.PropertyTypeOverrides = new List<SmartObjectPropertyTypeOverride>();
            if (Database.Scripts == null) Database.Scripts = new List<string>();
            if (Verification.SqlObjects == null) Verification.SqlObjects = new List<SqlObjectExpectation>();
            if (Verification.Queries == null) Verification.Queries = new List<QueryExpectation>();
            if (Verification.SmartObjectServiceObjects == null) Verification.SmartObjectServiceObjects = new List<string>();

            Require(Name, "name");
            if (!string.IsNullOrWhiteSpace(Application.RootCategoryPath))
            {
                Application.RootCategoryPath = Application.RootCategoryPath.Trim().TrimEnd('\\', '/');
                if (Application.RootCategoryPath.Length == 0)
                {
                    throw new CliException("application.rootCategoryPath must contain at least one category name.");
                }
                var segments = Application.RootCategoryPath.Split(new[] { '\\', '/' }, StringSplitOptions.RemoveEmptyEntries);
                var leaf = segments[segments.Length - 1];
                if (string.Equals(leaf, "Data", StringComparison.OrdinalIgnoreCase))
                {
                    throw new CliException("application.rootCategoryPath must be the solution root, not its Data subfolder.");
                }
            }
            Require(Database.Server, "database.server");
            Require(Database.Name, "database.name");
            Require(K2.Host, "k2.host");
            Require(K2.ServiceInstance.SystemName, "k2.serviceInstance.systemName");
            if (K2.Port <= 0 || K2.Port > 65535) throw new CliException("k2.port must be between 1 and 65535.");
            if (Database.CommandTimeoutSeconds <= 0) Database.CommandTimeoutSeconds = 120;
            if (K2.ServiceInstance.CommandTimeoutSeconds <= 0) K2.ServiceInstance.CommandTimeoutSeconds = 30;
            var overrideKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var item in K2.SmartObjects.PropertyTypeOverrides)
            {
                if (item == null) throw new CliException("k2.smartObjects.propertyTypeOverrides cannot contain null entries.");
                Require(item.SmartObject, "k2.smartObjects.propertyTypeOverrides.smartObject");
                Require(item.Property, "k2.smartObjects.propertyTypeOverrides.property");
                item.Type = string.IsNullOrWhiteSpace(item.Type) ? "File" : item.Type.Trim();
                if (!string.Equals(item.Type, "File", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("k2.smartObjects.propertyTypeOverrides currently supports only type 'File'.");
                if (!overrideKeys.Add(item.SmartObject + "\n" + item.Property))
                    throw new CliException("Duplicate SmartObject property type override: " + item.SmartObject + "." + item.Property);
            }
            var systemMappingKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var item in K2.SmartObjects.SystemValueMappings)
            {
                if (item == null) throw new CliException("k2.smartObjects.systemValueMappings cannot contain null entries.");
                Require(item.SmartObject, "k2.smartObjects.systemValueMappings.smartObject");
                Require(item.Method, "k2.smartObjects.systemValueMappings.method");
                Require(item.Target, "k2.smartObjects.systemValueMappings.target");
                Require(item.Value, "k2.smartObjects.systemValueMappings.value");
                if (!string.Equals(item.Value, "ConnectedUserFQN", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("k2.smartObjects.systemValueMappings currently supports only ConnectedUserFQN.");
                if (!systemMappingKeys.Add(item.SmartObject + "\n" + item.Method + "\n" + item.Target))
                    throw new CliException("Duplicate SmartObject system-value mapping: " +
                        item.SmartObject + "." + item.Method + "." + item.Target);
            }

            if (!Regex.IsMatch(K2.ServiceInstance.SystemName, @"^[A-Za-z0-9_.-]+$"))
            {
                throw new CliException("k2.serviceInstance.systemName may contain only letters, digits, underscore, dot, and hyphen.");
            }
            if (string.IsNullOrWhiteSpace(K2.ServiceInstance.DisplayName))
            {
                K2.ServiceInstance.DisplayName = K2.ServiceInstance.SystemName;
            }
            if (string.IsNullOrWhiteSpace(K2.ServiceInstance.Description))
            {
                K2.ServiceInstance.Description = "Managed by k2sql for " + Name;
            }
            if (string.IsNullOrWhiteSpace(K2.ServiceInstance.SqlServer)) K2.ServiceInstance.SqlServer = Database.Server;
            if (string.IsNullOrWhiteSpace(K2.ServiceInstance.Database)) K2.ServiceInstance.Database = Database.Name;
            if (string.IsNullOrWhiteSpace(K2.ServiceInstance.AuthenticationMode)) K2.ServiceInstance.AuthenticationMode = "service-account";
            var mode = K2.ServiceInstance.AuthenticationMode.ToLowerInvariant();
            if (!ServiceInstanceOptions.Modes.Split('|').Contains(mode))
            {
                throw new CliException("k2.serviceInstance.authenticationMode must be service-account, impersonate, or static.");
            }
            if (mode == "static")
            {
                Require(K2.ServiceInstance.UserName, "k2.serviceInstance.userName");
                Require(K2.ServiceInstance.PasswordEnvironmentVariable, "k2.serviceInstance.passwordEnvironmentVariable");
            }
            if (!Database.IntegratedSecurity)
            {
                Require(Database.UserName, "database.userName");
                Require(Database.PasswordEnvironmentVariable, "database.passwordEnvironmentVariable");
            }

            foreach (var script in Database.Scripts)
            {
                var scriptPath = ResolvePath(script);
                if (!File.Exists(scriptPath)) throw new CliException("SQL script not found: " + scriptPath);
            }

            ValidateApprovalMatrices();
            ValidateMasterDetails();
            ValidateFormConstraints();
        }

        private void ValidateFormConstraints()
        {
            var keys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var constraint in FormConstraints)
            {
                if (constraint == null) throw new CliException("formConstraints entries cannot be null.");
                Require(constraint.SmartObject, "formConstraints.smartObject");
                Require(constraint.Property, "formConstraints.property");
                Require(constraint.Schema, "formConstraints.schema");
                Require(constraint.Table, "formConstraints.table");
                Require(constraint.Column, "formConstraints.column");
                ValidateSqlIdentifier(constraint.Schema, "formConstraints.schema");
                ValidateSqlIdentifier(constraint.Table, "formConstraints.table");
                ValidateSqlIdentifier(constraint.Column, "formConstraints.column");
                if (!keys.Add(constraint.SmartObject + "\n" + constraint.Property))
                    throw new CliException("Duplicate formConstraints SmartObject/property: " +
                        constraint.SmartObject + "." + constraint.Property);
                constraint.Format = (constraint.Format ?? string.Empty).Trim().ToLowerInvariant();
                if (!string.IsNullOrWhiteSpace(constraint.Format) &&
                    !FormConstraintDefinition.Formats.Split('|').Contains(constraint.Format, StringComparer.OrdinalIgnoreCase))
                    throw new CliException("formConstraints.format must be email, phone, url, or guid: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (constraint.MinLength.HasValue && constraint.MinLength.Value < 1)
                    throw new CliException("formConstraints.minLength must be positive: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (constraint.MaxLength.HasValue && constraint.MaxLength.Value < 1)
                    throw new CliException("formConstraints.maxLength must be positive: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (constraint.MinLength.HasValue && constraint.MaxLength.HasValue &&
                    constraint.MinLength.Value > constraint.MaxLength.Value)
                    throw new CliException("formConstraints.minLength cannot exceed maxLength: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (constraint.MustBeTrue &&
                    (constraint.MinLength.HasValue || constraint.MaxLength.HasValue ||
                     constraint.Minimum.HasValue || constraint.Maximum.HasValue ||
                     !string.IsNullOrWhiteSpace(constraint.Pattern) || !string.IsNullOrWhiteSpace(constraint.Format)))
                    throw new CliException("formConstraints.mustBeTrue cannot be combined with text constraints: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (!constraint.Required && !constraint.MustBeTrue && !constraint.MinLength.HasValue &&
                    !constraint.MaxLength.HasValue && !constraint.Minimum.HasValue && !constraint.Maximum.HasValue &&
                    string.IsNullOrWhiteSpace(constraint.Pattern) &&
                    string.IsNullOrWhiteSpace(constraint.Format))
                    throw new CliException("formConstraints must declare required, mustBeTrue, minLength, maxLength, pattern, or format: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (constraint.SourceConstraints == null) constraint.SourceConstraints = new List<string>();
                if (constraint.Minimum.HasValue && constraint.Maximum.HasValue &&
                    constraint.Minimum.Value > constraint.Maximum.Value)
                    throw new CliException("formConstraints.minimum cannot exceed maximum: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (constraint.Minimum.HasValue && constraint.Maximum.HasValue &&
                    constraint.Minimum.Value == constraint.Maximum.Value &&
                    (constraint.ExclusiveMinimum || constraint.ExclusiveMaximum))
                    throw new CliException("formConstraints exclusive numeric range cannot be empty: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (constraint.ExclusiveMinimum && !constraint.Minimum.HasValue)
                    throw new CliException("formConstraints.exclusiveMinimum requires minimum: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (constraint.ExclusiveMaximum && !constraint.Maximum.HasValue)
                    throw new CliException("formConstraints.exclusiveMaximum requires maximum: " +
                        constraint.SmartObject + "." + constraint.Property);
                if (constraint.SourceConstraints.Any(string.IsNullOrWhiteSpace) ||
                    constraint.SourceConstraints.Count != constraint.SourceConstraints.Distinct(StringComparer.OrdinalIgnoreCase).Count())
                    throw new CliException("formConstraints.sourceConstraints must contain unique non-empty SQL constraint names: " +
                        constraint.SmartObject + "." + constraint.Property);
            }
        }

        private void ValidateMasterDetails()
        {
            var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var relationship in MasterDetails)
            {
                if (relationship == null) throw new CliException("masterDetails entries cannot be null.");
                Require(relationship.Name, "masterDetails.name");
                if (!names.Add(relationship.Name)) throw new CliException("masterDetails.name values must be unique: " + relationship.Name);
                Require(relationship.MasterSchema, "masterDetails.masterSchema");
                Require(relationship.MasterTable, "masterDetails.masterTable");
                Require(relationship.MasterKey, "masterDetails.masterKey");
                Require(relationship.DetailSchema, "masterDetails.detailSchema");
                Require(relationship.DetailTable, "masterDetails.detailTable");
                Require(relationship.DetailKey, "masterDetails.detailKey");
                Require(relationship.DetailForeignKey, "masterDetails.detailForeignKey");
                ValidateSqlIdentifier(relationship.MasterSchema, "masterDetails.masterSchema");
                ValidateSqlIdentifier(relationship.MasterTable, "masterDetails.masterTable");
                ValidateSqlIdentifier(relationship.MasterKey, "masterDetails.masterKey");
                ValidateSqlIdentifier(relationship.DetailSchema, "masterDetails.detailSchema");
                ValidateSqlIdentifier(relationship.DetailTable, "masterDetails.detailTable");
                ValidateSqlIdentifier(relationship.DetailKey, "masterDetails.detailKey");
                ValidateSqlIdentifier(relationship.DetailForeignKey, "masterDetails.detailForeignKey");
                relationship.DeleteBehavior = string.IsNullOrWhiteSpace(relationship.DeleteBehavior)
                    ? "restrict"
                    : relationship.DeleteBehavior.Trim().ToLowerInvariant();
                if (!MasterDetailDefinition.Behaviors.Split('|').Contains(relationship.DeleteBehavior, StringComparer.OrdinalIgnoreCase))
                    throw new CliException("masterDetails.deleteBehavior must be restrict, no-action, or cascade: " + relationship.Name);
                AddSqlExpectation("table", relationship.MasterSchema, relationship.MasterTable);
                AddSqlExpectation("table", relationship.DetailSchema, relationship.DetailTable);
                AddServiceObjectExpectation(relationship.MasterSchema + "-" + relationship.MasterTable);
                AddServiceObjectExpectation(relationship.DetailSchema + "-" + relationship.DetailTable);
            }
        }

        private void ValidateApprovalMatrices()
        {
            var matrixCodes = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var matrix in ApprovalMatrices)
            {
                if (matrix == null) throw new CliException("approvalMatrices entries cannot be null.");
                Require(matrix.Name, "approvalMatrices.name");
                Require(matrix.Schema, "approvalMatrices.schema");
                Require(matrix.Table, "approvalMatrices.table");
                Require(matrix.ResolverProcedure, "approvalMatrices.resolverProcedure");
                Require(matrix.MatrixCode, "approvalMatrices.matrixCode");
                ValidateSqlIdentifier(matrix.Schema, "approvalMatrices.schema");
                ValidateSqlIdentifier(matrix.Table, "approvalMatrices.table");
                ValidateSqlIdentifier(matrix.ResolverProcedure, "approvalMatrices.resolverProcedure");
                if (!matrixCodes.Add(matrix.MatrixCode)) throw new CliException("approvalMatrices.matrixCode values must be unique: " + matrix.MatrixCode);
                if (matrix.Dimensions == null) matrix.Dimensions = new List<ApprovalMatrixDimension>();
                if (matrix.Rules == null || matrix.Rules.Count == 0) throw new CliException("Approval matrix must contain at least one rule: " + matrix.MatrixCode);
                var dimensionNames = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                foreach (var dimension in matrix.Dimensions)
                {
                    if (dimension == null) throw new CliException("Approval matrix dimensions cannot be null: " + matrix.MatrixCode);
                    Require(dimension.Name, "approvalMatrices.dimensions.name");
                    ValidateSqlIdentifier(dimension.Name, "approvalMatrices.dimensions.name");
                    if (!dimensionNames.Add(dimension.Name)) throw new CliException("Approval matrix dimension names must be unique: " + dimension.Name);
                    if (string.IsNullOrWhiteSpace(dimension.Type)) dimension.Type = "text";
                    var type = dimension.Type.ToLowerInvariant();
                    if (!ApprovalMatrixDimension.Types.Split('|').Contains(type))
                        throw new CliException("Approval matrix dimension type must be text, number, decimal, or guid: " + dimension.Name);
                    if (type == "text" && dimension.MaxLength <= 0) dimension.MaxLength = 100;
                    if (dimension.MaxLength > 4000) throw new CliException("Approval matrix text dimension maxLength cannot exceed 4000: " + dimension.Name);
                }
                var ruleKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                foreach (var rule in matrix.Rules)
                {
                    if (rule == null) throw new CliException("Approval matrix rules cannot be null: " + matrix.MatrixCode);
                    Require(rule.Key, "approvalMatrices.rules.key");
                    if (!ruleKeys.Add(rule.Key)) throw new CliException("Approval matrix rule keys must be unique within " + matrix.MatrixCode + ": " + rule.Key);
                    if (rule.Stage <= 0) throw new CliException("Approval matrix rule stage must be positive: " + matrix.MatrixCode + "/" + rule.Key);
                    if (rule.MinAmount < 0) throw new CliException("Approval matrix rule minAmount cannot be negative: " + matrix.MatrixCode + "/" + rule.Key);
                    if (rule.MaxAmount.HasValue && rule.MaxAmount.Value <= rule.MinAmount)
                        throw new CliException("Approval matrix rule maxAmount must be greater than minAmount: " + matrix.MatrixCode + "/" + rule.Key);
                    if (rule.Priority <= 0) rule.Priority = 100;
                    if (string.IsNullOrWhiteSpace(rule.ApproverType)) rule.ApproverType = "User";
                    if (!ApprovalMatrixRule.ApproverTypes.Split('|').Contains(rule.ApproverType, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("Approval matrix approverType must be User, Group, Role, or K2String: " + matrix.MatrixCode + "/" + rule.Key);
                    if (string.IsNullOrWhiteSpace(rule.Approver)) rule.Approver = "$designer";
                    if (rule.Conditions == null) rule.Conditions = new Dictionary<string, object>(StringComparer.OrdinalIgnoreCase);
                    foreach (var condition in rule.Conditions.Keys)
                        if (!dimensionNames.Contains(condition)) throw new CliException("Approval matrix rule uses an undeclared dimension '" + condition + "': " + matrix.MatrixCode + "/" + rule.Key);
                }

                AddSqlExpectation("table", matrix.Schema, matrix.Table);
                AddSqlExpectation("procedure", matrix.Schema, matrix.ResolverProcedure);
                AddServiceObjectExpectation(matrix.Schema + "-" + matrix.Table);
                AddServiceObjectExpectation(matrix.Schema + "-" + matrix.ResolverProcedure);
            }
        }

        private void AddSqlExpectation(string type, string schema, string name)
        {
            if (!Verification.SqlObjects.Any(x => x != null && string.Equals(x.Type, type, StringComparison.OrdinalIgnoreCase) &&
                string.Equals(x.Schema, schema, StringComparison.OrdinalIgnoreCase) && string.Equals(x.Name, name, StringComparison.OrdinalIgnoreCase)))
                Verification.SqlObjects.Add(new SqlObjectExpectation { Type = type, Schema = schema, Name = name });
        }

        private void AddServiceObjectExpectation(string name)
        {
            if (!Verification.SmartObjectServiceObjects.Contains(name, StringComparer.OrdinalIgnoreCase))
                Verification.SmartObjectServiceObjects.Add(name);
        }

        private static void ValidateSqlIdentifier(string value, string field)
        {
            if (!Regex.IsMatch(value, @"^[A-Za-z_][A-Za-z0-9_]*$"))
                throw new CliException(field + " must be a conventional SQL identifier: " + value);
        }

        public string ResolvePath(string relativeOrAbsolute)
        {
            return Path.GetFullPath(Path.IsPathRooted(relativeOrAbsolute)
                ? relativeOrAbsolute
                : Path.Combine(BaseDirectory, relativeOrAbsolute));
        }

        private static void Require(string value, string field)
        {
            if (string.IsNullOrWhiteSpace(value)) throw new CliException("Manifest field '" + field + "' is required.");
        }
    }

    public sealed class ApplicationOptions
    {
        public string RootCategoryPath { get; set; }

        [ScriptIgnore]
        public string DataCategoryPath
        {
            get
            {
                return string.IsNullOrWhiteSpace(RootCategoryPath)
                    ? null
                    : RootCategoryPath + "\\Data";
            }
        }
    }

    public sealed class DatabaseOptions
    {
        public string Server { get; set; }
        [ManifestField(Required=true,Min=1)] public string Name { get; set; }
        public bool IntegratedSecurity { get; set; }
        public string UserName { get; set; }
        public string PasswordEnvironmentVariable { get; set; }
        public bool CreateIfMissing { get; set; }
        public int CommandTimeoutSeconds { get; set; }
        public string RuntimePrincipal { get; set; }
        public List<string> Scripts { get; set; }

        public DatabaseOptions()
        {
            Server = "localhost";
            IntegratedSecurity = true;
            CreateIfMissing = true;
            CommandTimeoutSeconds = 120;
            Scripts = new List<string>();
        }
    }

    public sealed class K2Options
    {
        public string Host { get; set; }
        [ManifestField(Min=1,Max=65535)] public int Port { get; set; }
        public bool Integrated { get; set; }
        public string SecurityLabel { get; set; }
        public string Domain { get; set; }
        public string UserName { get; set; }
        public string PasswordEnvironmentVariable { get; set; }
        [ManifestField(Required=true)] public ServiceInstanceOptions ServiceInstance { get; set; }
        public SmartObjectGenerationOptions SmartObjects { get; set; }

        public K2Options()
        {
            Host = "localhost";
            Port = 5555;
            Integrated = true;
            SecurityLabel = "K2";
            ServiceInstance = new ServiceInstanceOptions();
            SmartObjects = new SmartObjectGenerationOptions();
        }
    }

    public sealed class ApprovalMatrixDefinition
    {
        [ManifestField(Required=true)] public string Name { get; set; }
        [ManifestField(Required=true)] public string Schema { get; set; }
        public string Table { get; set; }
        public string ResolverProcedure { get; set; }
        [ManifestField(Required=true)] public string MatrixCode { get; set; }
        public List<ApprovalMatrixDimension> Dimensions { get; set; }
        [ManifestField(Required=true,Min=1)] public List<ApprovalMatrixRule> Rules { get; set; }

        public ApprovalMatrixDefinition()
        {
            Table = "ApprovalMatrixRule";
            ResolverProcedure = "ResolveApprovalMatrix";
            Dimensions = new List<ApprovalMatrixDimension>();
            Rules = new List<ApprovalMatrixRule>();
        }
    }

    public sealed class MasterDetailDefinition
    {
        internal const string Behaviors = "restrict|no-action|cascade";
        [ManifestField(Required=true)] public string Name { get; set; }
        [ManifestField(Required=true)] public string MasterSchema { get; set; }
        [ManifestField(Required=true)] public string MasterTable { get; set; }
        [ManifestField(Required=true)] public string MasterKey { get; set; }
        [ManifestField(Required=true)] public string DetailSchema { get; set; }
        [ManifestField(Required=true)] public string DetailTable { get; set; }
        [ManifestField(Required=true)] public string DetailKey { get; set; }
        [ManifestField(Required=true)] public string DetailForeignKey { get; set; }
        [ManifestField(Options=Behaviors)] public string DeleteBehavior { get; set; }
        public bool RequireIdentityMasterKey { get; set; }
        public bool RequireForeignKeyIndex { get; set; }

        public MasterDetailDefinition()
        {
            DeleteBehavior = "restrict";
            RequireIdentityMasterKey = true;
            RequireForeignKeyIndex = true;
        }
    }

    public sealed class ApprovalMatrixDimension
    {
        internal const string Types = "text|number|decimal|guid";
        [ManifestField(Required=true,Min=1)] public string Name { get; set; }
        [ManifestField(Options=Types)] public string Type { get; set; }
        [ManifestField(Max=4000)] public int MaxLength { get; set; }

        public ApprovalMatrixDimension()
        {
            Type = "text";
            MaxLength = 100;
        }
    }

    public sealed class ApprovalMatrixRule
    {
        internal const string ApproverTypes = "User|Group|Role|K2String";
        [ManifestField(Required=true,Min=1)] public string Key { get; set; }
        [ManifestField(Required=true,Min=1)] public int Stage { get; set; }
        public decimal MinAmount { get; set; }
        public decimal? MaxAmount { get; set; }
        public int Priority { get; set; }
        public Dictionary<string, object> Conditions { get; set; }
        [ManifestField(Options=ApproverTypes)] public string ApproverType { get; set; }
        public string Approver { get; set; }
        public string ApproverLabel { get; set; }
        public bool IsActive { get; set; }

        public ApprovalMatrixRule()
        {
            Priority = 100;
            Conditions = new Dictionary<string, object>(StringComparer.OrdinalIgnoreCase);
            ApproverType = "User";
            Approver = "$designer";
            IsActive = true;
        }
    }

    public sealed class ServiceInstanceOptions
    {
        internal const string Modes = "service-account|impersonate|static";
        [ManifestField(Required=true,Min=1)] public string SystemName { get; set; }
        public string DisplayName { get; set; }
        public string Description { get; set; }
        public string SqlServer { get; set; }
        public string Database { get; set; }
        [ManifestField(Options=Modes)] public string AuthenticationMode { get; set; }
        public string UserName { get; set; }
        public string PasswordEnvironmentVariable { get; set; }
        public int CommandTimeoutSeconds { get; set; }
        public bool UseNativeSqlExecution { get; set; }
        public bool UseSqlPaging { get; set; }
        public bool EncryptConnection { get; set; }
        public bool OnDifferentSqlServer { get; set; }

        public ServiceInstanceOptions()
        {
            AuthenticationMode = "service-account";
            CommandTimeoutSeconds = 30;
            UseNativeSqlExecution = true;
        }
    }

    public sealed class SmartObjectGenerationOptions
    {
        public bool CreateNew { get; set; }
        public bool UpdateExisting { get; set; }
        public bool DeleteRemoved { get; set; }
        public List<SmartObjectPropertyTypeOverride> PropertyTypeOverrides { get; set; }
        public bool ProtectedService { get; set; }
        public List<NativeRoleMethod> NativeRoleMethods { get; set; }
        public List<SmartObjectSystemValueMapping> SystemValueMappings { get; set; }

        public SmartObjectGenerationOptions()
        {
            CreateNew = true;
            UpdateExisting = true;
            DeleteRemoved = false;
            PropertyTypeOverrides = new List<SmartObjectPropertyTypeOverride>();
            SystemValueMappings = new List<SmartObjectSystemValueMapping>();
            NativeRoleMethods = new List<NativeRoleMethod>();
        }
    }

    public sealed class SmartObjectPropertyTypeOverride
    {
        [ManifestField(Required=true)] public string SmartObject { get; set; }
        [ManifestField(Required=true)] public string Property { get; set; }
        [ManifestField(Options="File")] public string Type { get; set; }

        public SmartObjectPropertyTypeOverride()
        {
            Type = "File";
        }
    }

    public sealed class SmartObjectSystemValueMapping
    {
        [ManifestField(Required=true)] public string SmartObject { get; set; }
        [ManifestField(Required=true)] public string Method { get; set; }
        [ManifestField(Required=true)] public string Target { get; set; }
        [ManifestField(Options="ConnectedUserFQN")] public string Value { get; set; }

        public SmartObjectSystemValueMapping()
        {
            Value = "ConnectedUserFQN";
        }
    }

    public sealed class FormConstraintDefinition
    {
        internal const string Formats = "email|phone|url|guid";
        [ManifestField(Required=true)] public string SmartObject { get; set; }
        [ManifestField(Required=true)] public string Property { get; set; }
        [ManifestField(Required=true)] public string Schema { get; set; }
        [ManifestField(Required=true)] public string Table { get; set; }
        [ManifestField(Required=true)] public string Column { get; set; }
        public bool Required { get; set; }
        public int? MinLength { get; set; }
        public int? MaxLength { get; set; }
        [ManifestField(Options=Formats)] public string Format { get; set; }
        public string Pattern { get; set; }
        public bool MustBeTrue { get; set; }
        public decimal? Minimum { get; set; }
        public decimal? Maximum { get; set; }
        public bool ExclusiveMinimum { get; set; }
        public bool ExclusiveMaximum { get; set; }
        public List<string> SourceConstraints { get; set; }

        public FormConstraintDefinition()
        {
            SourceConstraints = new List<string>();
        }
    }

    public sealed class VerificationOptions
    {
        public List<SqlObjectExpectation> SqlObjects { get; set; }
        public List<QueryExpectation> Queries { get; set; }
        public List<string> SmartObjectServiceObjects { get; set; }
        public int MinimumGeneratedSmartObjects { get; set; }
        public bool SmokeTestListMethods { get; set; }

        public VerificationOptions()
        {
            SqlObjects = new List<SqlObjectExpectation>();
            Queries = new List<QueryExpectation>();
            SmartObjectServiceObjects = new List<string>();
            MinimumGeneratedSmartObjects = 1;
            SmokeTestListMethods = true;
        }
    }

    public sealed class SqlObjectExpectation
    {
        public string Type { get; set; }
        public string Schema { get; set; }
        public string Name { get; set; }
    }

    public sealed class QueryExpectation
    {
        public string Name { get; set; }
        public string Sql { get; set; }
        public string ExpectedScalar { get; set; }
    }

    internal sealed class CliException : Exception
    {
        public CliException(string message) : base(message) { }
    }
}

using System;
using System.Collections.Generic;
using System.Data;
using System.Data.SqlClient;
using System.Globalization;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;

namespace K2SqlCli
{
    internal sealed class SqlDeployer
    {
        private static readonly HashSet<string> ProtectedDatabases = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "master", "model", "msdb", "tempdb", "K2"
        };

        private readonly DeploymentManifest _manifest;

        public SqlDeployer(DeploymentManifest manifest)
        {
            _manifest = manifest;
        }

        public void CheckConnection()
        {
            using (var connection = OpenConnection("master"))
            using (var command = connection.CreateCommand())
            {
                command.CommandText = "SELECT CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(128))";
                command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                var version = Convert.ToString(command.ExecuteScalar(), CultureInfo.InvariantCulture);
                Console.WriteLine("SQL connection: OK (" + version + ")");
            }
        }

        public bool DatabaseExists()
        {
            using (var connection = OpenConnection("master"))
            using (var command = connection.CreateCommand())
            {
                command.CommandText = "SELECT COUNT(*) FROM sys.databases WHERE name = @name";
                command.Parameters.AddWithValue("@name", _manifest.Database.Name);
                return Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) == 1;
            }
        }

        private Guid ApplicationDatabaseId()
        {
            using(var connection=OpenConnection("master"))
            using(var command=connection.CreateCommand())
            {
                command.CommandText="SELECT service_broker_guid FROM sys.databases WHERE name=@name";
                command.Parameters.AddWithValue("@name",_manifest.Database.Name);
                var id=command.ExecuteScalar();
                if(!(id is Guid) || (Guid)id==Guid.Empty)throw new CliException("Missing database identity.");
                return (Guid)id;
            }
        }
        public void AssertOwnedDatabase()
        {
            if(!_manifest.K2.SmartObjects.ProtectedService)return;
            Guid id;
            if(!Guid.TryParse(File.ReadAllText(_manifest.ManifestPath+".database-id"),out id) || ApplicationDatabaseId()!=id)
                throw new CliException("Database identity differs from the protected deployment receipt.");
        }

        public void EnsureDatabase()
        {
            if (DatabaseExists())
            {
                if(_manifest.K2.SmartObjects.ProtectedService)throw new CliException("Use a new dedicated database for protected creation.");
                Console.WriteLine("Database: exists (" + _manifest.Database.Name + ")");
                return;
            }
            if (!_manifest.Database.CreateIfMissing)
            {
                throw new CliException("Database does not exist and createIfMissing is false: " + _manifest.Database.Name);
            }
            using (var connection = OpenConnection("master"))
            using (var command = connection.CreateCommand())
            {
                command.CommandText = "CREATE DATABASE " + QuoteIdentifier(_manifest.Database.Name);
                command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                command.ExecuteNonQuery();
            }
            if(_manifest.K2.SmartObjects.ProtectedService)
                using(var file=new StreamWriter(new FileStream(_manifest.ManifestPath+".database-id",FileMode.CreateNew,FileAccess.Write)))
                    file.Write(ApplicationDatabaseId().ToString());
            Console.WriteLine("Database: created (" + _manifest.Database.Name + ")");
        }

        public void RunScripts()
        {
            using (var connection = OpenConnection(_manifest.Database.Name))
            {
                foreach (var script in _manifest.Database.Scripts)
                {
                    var path = _manifest.ResolvePath(script);
                    var batches = SplitBatches(File.ReadAllText(path));
                    using (var transaction = connection.BeginTransaction())
                    {
                        try
                        {
                            foreach (var batch in batches)
                            {
                                for (var repeat = 0; repeat < batch.RepeatCount; repeat++)
                                {
                                    using (var command = connection.CreateCommand())
                                    {
                                        command.Transaction = transaction;
                                        command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                                        command.CommandText = batch.Sql;
                                        command.ExecuteNonQuery();
                                    }
                                }
                            }
                            transaction.Commit();
                        }
                        catch
                        {
                            transaction.Rollback();
                            throw;
                        }
                    }
                    Console.WriteLine("SQL script: applied (" + Path.GetFileName(path) + ")");
                }
            }
        }

        public void ApplyApprovalMatrices()
        {
            if (_manifest.ApprovalMatrices.Count == 0) return;
            using (var connection = OpenConnection(_manifest.Database.Name))
                new ApprovalMatrixSql(_manifest).Apply(connection, _manifest.Database.CommandTimeoutSeconds);
        }

        public void EnsureRuntimeAccess()
        {
            var principal = _manifest.Database.RuntimePrincipal;
            if (string.IsNullOrWhiteSpace(principal))
            {
                return;
            }
            using (var connection = OpenConnection(_manifest.Database.Name))
            using (var command = connection.CreateCommand())
            {
                var quoted = QuoteIdentifier(principal);
                command.CommandText =
                    "IF DATABASE_PRINCIPAL_ID(@principal) IS NULL CREATE USER " + quoted + " FOR LOGIN " + quoted + "; " +
                    "GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE, VIEW DEFINITION TO " + quoted + ";";
                command.Parameters.AddWithValue("@principal", principal);
                command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                command.ExecuteNonQuery();
            }
            Console.WriteLine("SQL runtime access: granted (" + principal + ")");
        }

        public void Verify()
        {
            if (!DatabaseExists()) throw new CliException("Database verification failed; database is missing.");
            using (var connection = OpenConnection(_manifest.Database.Name))
            {
                foreach (var expected in _manifest.Verification.SqlObjects)
                {
                    VerifyObject(connection, expected);
                }
                foreach (var query in _manifest.Verification.Queries)
                {
                    VerifyQuery(connection, query);
                }
                VerifyFormConstraints(connection);
                VerifyMasterDetails(connection);
                new ApprovalMatrixSql(_manifest).Verify(connection, _manifest.Database.CommandTimeoutSeconds);
            }
            Console.WriteLine("SQL verification: OK");
        }

        public void InspectApprovalMatrices()
        {
            if (_manifest.ApprovalMatrices.Count == 0) return;
            using (var connection = OpenConnection(_manifest.Database.Name))
                new ApprovalMatrixSql(_manifest).Inspect(connection, _manifest.Database.CommandTimeoutSeconds);
        }

        public void InspectMasterDetails()
        {
            if (_manifest.MasterDetails.Count == 0) return;
            using (var connection = OpenConnection(_manifest.Database.Name))
            {
                VerifyMasterDetails(connection);
                foreach (var relationship in _manifest.MasterDetails)
                {
                    Console.WriteLine("Master-detail: " + relationship.Name + " (" +
                        relationship.MasterSchema + "." + relationship.MasterTable + "." + relationship.MasterKey +
                        " -> " + relationship.DetailSchema + "." + relationship.DetailTable + "." + relationship.DetailForeignKey +
                        ", detail key " + relationship.DetailKey + ", delete=" + relationship.DeleteBehavior + ")");
                }
            }
        }

        private void VerifyMasterDetails(SqlConnection connection)
        {
            foreach (var relationship in _manifest.MasterDetails)
            {
                VerifyPrimaryKey(connection, relationship.MasterSchema, relationship.MasterTable, relationship.MasterKey, relationship.Name + " master");
                VerifyPrimaryKey(connection, relationship.DetailSchema, relationship.DetailTable, relationship.DetailKey, relationship.Name + " detail");
                if (relationship.RequireIdentityMasterKey)
                {
                    const string identitySql = @"SELECT COUNT(*) FROM sys.columns c
INNER JOIN sys.tables t ON t.object_id=c.object_id INNER JOIN sys.schemas s ON s.schema_id=t.schema_id
WHERE s.name=@schema AND t.name=@table AND c.name=@column AND c.is_identity=1";
                    if (ExecuteCount(connection, identitySql, relationship.MasterSchema, relationship.MasterTable, relationship.MasterKey) != 1)
                        throw new CliException("Master-detail '" + relationship.Name + "' requires an IDENTITY master key so Create returns a generated parent ID: " + relationship.MasterSchema + "." + relationship.MasterTable + "." + relationship.MasterKey);
                }

                const string foreignKeySql = @"SELECT COUNT(*) FROM sys.foreign_key_columns fkc
INNER JOIN sys.foreign_keys fk ON fk.object_id=fkc.constraint_object_id
INNER JOIN sys.tables dt ON dt.object_id=fkc.parent_object_id INNER JOIN sys.schemas ds ON ds.schema_id=dt.schema_id
INNER JOIN sys.columns dc ON dc.object_id=dt.object_id AND dc.column_id=fkc.parent_column_id
INNER JOIN sys.tables mt ON mt.object_id=fkc.referenced_object_id INNER JOIN sys.schemas ms ON ms.schema_id=mt.schema_id
INNER JOIN sys.columns mc ON mc.object_id=mt.object_id AND mc.column_id=fkc.referenced_column_id
WHERE ds.name=@detailSchema AND dt.name=@detailTable AND dc.name=@detailColumn
AND ms.name=@masterSchema AND mt.name=@masterTable AND mc.name=@masterColumn
AND fk.delete_referential_action_desc=@deleteAction";
                using (var command = connection.CreateCommand())
                {
                    command.CommandText = foreignKeySql;
                    command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                    command.Parameters.AddWithValue("@detailSchema", relationship.DetailSchema);
                    command.Parameters.AddWithValue("@detailTable", relationship.DetailTable);
                    command.Parameters.AddWithValue("@detailColumn", relationship.DetailForeignKey);
                    command.Parameters.AddWithValue("@masterSchema", relationship.MasterSchema);
                    command.Parameters.AddWithValue("@masterTable", relationship.MasterTable);
                    command.Parameters.AddWithValue("@masterColumn", relationship.MasterKey);
                    command.Parameters.AddWithValue("@deleteAction", relationship.DeleteBehavior == "cascade" ? "CASCADE" : "NO_ACTION");
                    if (Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) != 1)
                        throw new CliException("Master-detail '" + relationship.Name + "' is missing the expected foreign key/delete behavior from " + relationship.DetailSchema + "." + relationship.DetailTable + "." + relationship.DetailForeignKey + " to " + relationship.MasterSchema + "." + relationship.MasterTable + "." + relationship.MasterKey + ".");
                }

                const string compatibleTypesSql = @"SELECT COUNT(*) FROM sys.columns dc
INNER JOIN sys.tables dt ON dt.object_id=dc.object_id INNER JOIN sys.schemas ds ON ds.schema_id=dt.schema_id
CROSS JOIN sys.columns mc INNER JOIN sys.tables mt ON mt.object_id=mc.object_id INNER JOIN sys.schemas ms ON ms.schema_id=mt.schema_id
WHERE ds.name=@detailSchema AND dt.name=@detailTable AND dc.name=@detailColumn
AND ms.name=@masterSchema AND mt.name=@masterTable AND mc.name=@masterColumn
AND dc.system_type_id=mc.system_type_id AND dc.user_type_id=mc.user_type_id
AND dc.max_length=mc.max_length AND dc.precision=mc.precision AND dc.scale=mc.scale";
                using (var command = connection.CreateCommand())
                {
                    command.CommandText = compatibleTypesSql;
                    command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                    command.Parameters.AddWithValue("@detailSchema", relationship.DetailSchema);
                    command.Parameters.AddWithValue("@detailTable", relationship.DetailTable);
                    command.Parameters.AddWithValue("@detailColumn", relationship.DetailForeignKey);
                    command.Parameters.AddWithValue("@masterSchema", relationship.MasterSchema);
                    command.Parameters.AddWithValue("@masterTable", relationship.MasterTable);
                    command.Parameters.AddWithValue("@masterColumn", relationship.MasterKey);
                    if (Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) != 1)
                        throw new CliException("Master-detail '" + relationship.Name + "' master key and detail foreign key SQL types do not match exactly.");
                }

                if (relationship.RequireForeignKeyIndex)
                {
                    const string indexSql = @"SELECT COUNT(*) FROM sys.indexes i
INNER JOIN sys.index_columns ic ON ic.object_id=i.object_id AND ic.index_id=i.index_id AND ic.key_ordinal=1
INNER JOIN sys.columns c ON c.object_id=ic.object_id AND c.column_id=ic.column_id
INNER JOIN sys.tables t ON t.object_id=i.object_id INNER JOIN sys.schemas s ON s.schema_id=t.schema_id
WHERE s.name=@schema AND t.name=@table AND c.name=@column AND i.is_disabled=0 AND i.is_hypothetical=0";
                    if (ExecuteCount(connection, indexSql, relationship.DetailSchema, relationship.DetailTable, relationship.DetailForeignKey) < 1)
                        throw new CliException("Master-detail '" + relationship.Name + "' requires an index whose leading column is the detail foreign key: " + relationship.DetailSchema + "." + relationship.DetailTable + "." + relationship.DetailForeignKey);
                }
                Console.WriteLine("SQL master-detail verification: OK (" + relationship.Name + ")");
            }
        }

        private void VerifyFormConstraints(SqlConnection connection)
        {
            const string columnSql = @"SELECT TYPE_NAME(c.system_type_id), c.max_length, c.is_nullable,
CASE WHEN c.default_object_id <> 0 THEN 1 ELSE 0 END AS has_default,
c.is_identity, c.is_computed
FROM sys.columns c
INNER JOIN sys.tables t ON t.object_id=c.object_id
INNER JOIN sys.schemas s ON s.schema_id=t.schema_id
WHERE s.name=@schema AND t.name=@table AND c.name=@column";
            const string checkSql = @"SELECT COUNT(*) FROM sys.check_constraints cc
INNER JOIN sys.tables t ON t.object_id=cc.parent_object_id
INNER JOIN sys.schemas s ON s.schema_id=t.schema_id
WHERE s.name=@schema AND t.name=@table AND cc.name=@constraint";

            foreach (var constraint in _manifest.FormConstraints)
            {
                string typeName;
                short maxLength;
                bool isNullable;
                bool hasDefault;
                bool isIdentity;
                bool isComputed;
                using (var command = connection.CreateCommand())
                {
                    command.CommandText = columnSql;
                    command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                    command.Parameters.AddWithValue("@schema", constraint.Schema);
                    command.Parameters.AddWithValue("@table", constraint.Table);
                    command.Parameters.AddWithValue("@column", constraint.Column);
                    using (var reader = command.ExecuteReader())
                    {
                        if (!reader.Read())
                            throw new CliException("Form constraint column is missing: " +
                                constraint.Schema + "." + constraint.Table + "." + constraint.Column);
                        typeName = reader.GetString(0);
                        maxLength = reader.GetInt16(1);
                        isNullable = reader.GetBoolean(2);
                        hasDefault = reader.GetInt32(3) == 1;
                        isIdentity = reader.GetBoolean(4);
                        isComputed = reader.GetBoolean(5);
                        if (reader.Read())
                            throw new CliException("Form constraint column lookup was ambiguous: " +
                                constraint.Schema + "." + constraint.Table + "." + constraint.Column);
                    }
                }

                var boundedTextLength = GetBoundedTextLength(typeName, maxLength);
                if (boundedTextLength.HasValue)
                {
                    if (!constraint.MaxLength.HasValue)
                        throw new CliException("Form constraint must declare maxLength=" + boundedTextLength.Value +
                            " to prevent UI-to-SQL truncation for " + constraint.SmartObject + "." + constraint.Property +
                            " (" + constraint.Schema + "." + constraint.Table + "." + constraint.Column + ").");
                    if (constraint.MaxLength.Value != boundedTextLength.Value)
                        throw new CliException("Form constraint maxLength mismatch for " +
                            constraint.SmartObject + "." + constraint.Property + ": manifest=" +
                            constraint.MaxLength.Value + ", SQL=" + boundedTextLength.Value + ".");
                }

                if (!isNullable && !hasDefault && !isIdentity && !isComputed && !constraint.Required)
                    throw new CliException("Form constraint must declare required=true for non-null SQL column " +
                        constraint.Schema + "." + constraint.Table + "." + constraint.Column + ".");

                foreach (var sourceConstraint in constraint.SourceConstraints)
                {
                    using (var command = connection.CreateCommand())
                    {
                        command.CommandText = checkSql;
                        command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                        command.Parameters.AddWithValue("@schema", constraint.Schema);
                        command.Parameters.AddWithValue("@table", constraint.Table);
                        command.Parameters.AddWithValue("@constraint", sourceConstraint);
                        if (Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) != 1)
                            throw new CliException("Form constraint source CHECK is missing from " +
                                constraint.Schema + "." + constraint.Table + ": " + sourceConstraint);
                    }
                }

                Console.WriteLine("SQL form constraint verification: OK (" +
                    constraint.SmartObject + "." + constraint.Property + ")");
            }
        }

        private static int? GetBoundedTextLength(string typeName, short maxLength)
        {
            if (maxLength < 0) return null;
            if (string.Equals(typeName, "nvarchar", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(typeName, "nchar", StringComparison.OrdinalIgnoreCase))
                return maxLength / 2;
            if (string.Equals(typeName, "varchar", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(typeName, "char", StringComparison.OrdinalIgnoreCase))
                return maxLength;
            return null;
        }

        private void VerifyPrimaryKey(SqlConnection connection, string schema, string table, string column, string label)
        {
            const string sql = @"SELECT COUNT(*) FROM sys.indexes i
INNER JOIN sys.index_columns ic ON ic.object_id=i.object_id AND ic.index_id=i.index_id AND ic.key_ordinal=1
INNER JOIN sys.columns c ON c.object_id=ic.object_id AND c.column_id=ic.column_id
INNER JOIN sys.tables t ON t.object_id=i.object_id INNER JOIN sys.schemas s ON s.schema_id=t.schema_id
WHERE i.is_primary_key=1 AND s.name=@schema AND t.name=@table AND c.name=@column";
            if (ExecuteCount(connection, sql, schema, table, column) != 1)
                throw new CliException("Master-detail " + label + " key is not the leading primary-key column: " + schema + "." + table + "." + column);
        }

        private int ExecuteCount(SqlConnection connection, string sql, string schema, string table, string column)
        {
            using (var command = connection.CreateCommand())
            {
                command.CommandText = sql;
                command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                command.Parameters.AddWithValue("@schema", schema);
                command.Parameters.AddWithValue("@table", table);
                command.Parameters.AddWithValue("@column", column);
                return Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture);
            }
        }

        public void DropDatabase()
        {
            AssertOwnedDatabase();
            if (ProtectedDatabases.Contains(_manifest.Database.Name))
            {
                throw new CliException("Refusing to drop protected database: " + _manifest.Database.Name);
            }
            if (!DatabaseExists())
            {
                Console.WriteLine("Database: already absent (" + _manifest.Database.Name + ")");
                return;
            }
            using (var connection = OpenConnection("master"))
            using (var command = connection.CreateCommand())
            {
                var quoted = QuoteIdentifier(_manifest.Database.Name);
                command.CommandText = "ALTER DATABASE " + quoted + " SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE " + quoted + ";";
                command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                command.ExecuteNonQuery();
            }
            Console.WriteLine("Database: dropped (" + _manifest.Database.Name + ")");
        }

        private void VerifyObject(SqlConnection connection, SqlObjectExpectation expected)
        {
            if (expected == null || string.IsNullOrWhiteSpace(expected.Name))
            {
                throw new CliException("Each verification.sqlObjects entry requires a name.");
            }
            var type = (expected.Type ?? "table").ToLowerInvariant();
            var typeCode = type == "table" ? "U" : type == "view" ? "V" : type == "procedure" || type == "stored-procedure" ? "P" : null;
            if (typeCode == null) throw new CliException("Unsupported SQL object type: " + type);
            using (var command = connection.CreateCommand())
            {
                command.CommandText = "SELECT COUNT(*) FROM sys.objects o INNER JOIN sys.schemas s ON s.schema_id=o.schema_id WHERE o.name=@name AND s.name=@schema AND o.type=@type";
                command.Parameters.AddWithValue("@name", expected.Name);
                command.Parameters.AddWithValue("@schema", string.IsNullOrWhiteSpace(expected.Schema) ? "dbo" : expected.Schema);
                command.Parameters.AddWithValue("@type", typeCode);
                if (Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) != 1)
                {
                    throw new CliException("Missing SQL " + type + ": " + (expected.Schema ?? "dbo") + "." + expected.Name);
                }
            }
            if (typeCode == "U")
            using (var command = connection.CreateCommand())
            {
                command.CommandText = "SELECT c.name FROM sys.computed_columns c JOIN sys.tables t ON t.object_id=c.object_id JOIN sys.schemas s ON s.schema_id=t.schema_id WHERE t.name=@name AND s.name=@schema";
                command.Parameters.AddWithValue("@name",expected.Name);
                command.Parameters.AddWithValue("@schema",string.IsNullOrWhiteSpace(expected.Schema)?"dbo":expected.Schema);
                using (var columns=command.ExecuteReader())
                    while(columns.Read())
                        Console.WriteLine("WARNING: computed column {0}.{1} can break generated Create or Update. Test an actual write or move the calculation to a read-only projection.",expected.Name,columns.GetString(0));
            }
        }

        private void VerifyQuery(SqlConnection connection, QueryExpectation expected)
        {
            if (expected == null || string.IsNullOrWhiteSpace(expected.Sql))
            {
                throw new CliException("Each verification.queries entry requires sql.");
            }
            using (var command = connection.CreateCommand())
            {
                command.CommandText = expected.Sql;
                command.CommandTimeout = _manifest.Database.CommandTimeoutSeconds;
                var actual = Convert.ToString(command.ExecuteScalar(), CultureInfo.InvariantCulture);
                if (expected.ExpectedScalar != null && !string.Equals(actual, expected.ExpectedScalar, StringComparison.Ordinal))
                {
                    throw new CliException("Query '" + (expected.Name ?? expected.Sql) + "' expected '" + expected.ExpectedScalar + "' but returned '" + actual + "'.");
                }
            }
        }

        private SqlConnection OpenConnection(string database)
        {
            var options = _manifest.Database;
            var builder = new SqlConnectionStringBuilder
            {
                DataSource = options.Server,
                InitialCatalog = database,
                IntegratedSecurity = options.IntegratedSecurity,
                ConnectTimeout = 15,
                ApplicationName = "k2sql"
            };
            if (!options.IntegratedSecurity)
            {
                builder.UserID = options.UserName;
                builder.Password = ReadRequiredEnvironmentVariable(options.PasswordEnvironmentVariable);
            }
            var connection = new SqlConnection(builder.ConnectionString);
            connection.Open();
            return connection;
        }

        private static string ReadRequiredEnvironmentVariable(string name)
        {
            var value = Environment.GetEnvironmentVariable(name);
            if (string.IsNullOrEmpty(value)) throw new CliException("Required environment variable is not set: " + name);
            return value;
        }

        private static string QuoteIdentifier(string name)
        {
            return "[" + name.Replace("]", "]]" ) + "]";
        }

        private static List<SqlBatch> SplitBatches(string sql)
        {
            var result = new List<SqlBatch>();
            var builder = new StringBuilder();
            var go = new Regex(@"^\s*GO(?:\s+(\d+))?\s*(?:--.*)?$", RegexOptions.IgnoreCase);
            using (var reader = new StringReader(sql))
            {
                string line;
                while ((line = reader.ReadLine()) != null)
                {
                    var match = go.Match(line);
                    if (!match.Success)
                    {
                        builder.AppendLine(line);
                        continue;
                    }
                    AddBatch(result, builder.ToString(), match.Groups[1].Success ? int.Parse(match.Groups[1].Value, CultureInfo.InvariantCulture) : 1);
                    builder.Length = 0;
                }
            }
            AddBatch(result, builder.ToString(), 1);
            return result;
        }

        private static void AddBatch(List<SqlBatch> batches, string sql, int repeatCount)
        {
            if (!string.IsNullOrWhiteSpace(sql)) batches.Add(new SqlBatch { Sql = sql, RepeatCount = repeatCount });
        }

        private sealed class SqlBatch
        {
            public string Sql { get; set; }
            public int RepeatCount { get; set; }
        }
    }
}

using System;
using System.Linq;
using System.Xml.Linq;

namespace K2SqlCli
{
    internal static class SelfTests
    {
        public static void Run()
        {
            TestProtectedManifest();
            var xml =
                "<smartobjectroot><methods><method name='List' type='list'>" +
                "<serviceinstances><serviceinstance><objects><object><methods><method name='List' type='list'>" +
                "<parameters><parameter name='UserFQN' type='System.String' sotype='text'><mappings>" +
                "<mapping type='parameter'><parameter name='UserFQN'/></mapping></mappings></parameter></parameters>" +
                "</method></methods></object></objects></serviceinstance></serviceinstances>" +
                "<parameters><parameter name='UserFQN' type='text'/></parameters>" +
                "<validation><requiredproperties><property name='UserFQN'/></requiredproperties></validation>" +
                "<input><property name='UserFQN'/></input><return/></method></methods></smartobjectroot>";
            var mapping = new SmartObjectSystemValueMapping
            {
                SmartObject = "APP_CommandSuggestion",
                Method = "List",
                Target = "UserFQN",
                Value = "ConnectedUserFQN"
            };
            var transformed = K2Manager.ApplySystemValueMapping(xml, mapping);
            var document = XDocument.Parse(transformed);
            var rootMethod = document.Root.Elements("methods").Elements("method").Single();
            Assert(!rootMethod.Elements("parameters").Elements("parameter").Any(), "system value is not exposed as a caller parameter");
            Assert(!rootMethod.Elements("input").Elements("property").Any(), "system value is not exposed as caller input");
            Assert(!rootMethod.Descendants("requiredproperties").Elements("property").Any(), "system value is not caller-required");
            var serviceParameter = rootMethod.Descendants("parameter").Single();
            var system = serviceParameter.Descendants("mapping").Single();
            Assert((string)system.Attribute("type") == "system" &&
                (string)system.Element("value") == "ConnectedUserFQN",
                "service parameter receives ConnectedUserFQN");
            Assert(K2Manager.ApplySystemValueMapping(transformed, mapping) == transformed,
                "system-value transformation is idempotent");
            var leafOnly = K2Manager.CleanupCategoryPaths(@"K2 Skills\APP.Application", false);
            Assert(leafOnly.SequenceEqual(new[] { @"K2 Skills\APP.Application\Data" }),
                "standalone cleanup owns only the Data leaf");
            var complete = K2Manager.CleanupCategoryPaths(@"K2 Skills\APP.Application\\", true);
            Assert(complete.SequenceEqual(new[] { @"K2 Skills\APP.Application\Data", @"K2 Skills\APP.Application" }),
                "builder cleanup deletes Data before the application root");
            Assert(K2Manager.CleanupCategoryPaths(null, true).Count == 0,
                "category cleanup is disabled without a configured application root");
            var table = "<smartobjectroot><methods><method name='Create'><serviceinstances><serviceinstance><objects><object>" +
                "<properties><property name='Actor' type='System.String' sotype='text'><mappings><mapping type='property'>" +
                "<property name='Actor'/></mapping></mappings></property></properties><methods><method name='Create'>" +
                "<input><property name='Actor'/></input></method></methods></object></objects></serviceinstance></serviceinstances>" +
                "<input><property name='Actor'/></input></method></methods></smartobjectroot>";
            var actor = new SmartObjectSystemValueMapping { SmartObject="Demo", Method="Create", Target="Actor", Value="ConnectedUserFQN" };
            var mapped = K2Manager.ApplySystemValueMapping(table,actor);
            Assert(mapped.Contains("ConnectedUserFQN") && K2Manager.ApplySystemValueMapping(mapped,actor)==mapped,
                "Table property mapping must follow method input and converge");
            bool refused = false;
            try { K2Manager.ApplySystemValueMapping(table.Replace("input>", "return>"),actor); }
            catch (CliException) { refused = true; }
            Assert(refused, "Return-only properties cannot become system inputs");
            Console.WriteLine("SELFTEST SUCCEEDED: server-side ConnectedUserFQN SmartObject method mapping and bounded category cleanup paths");
        }

        private static void TestProtectedManifest()
        {
            var m=new DeploymentManifest();
            m.Application.RootCategoryPath=@"K2 Skills\APP.Example";
            m.Database.Name="APP.Example";m.Database.CreateIfMissing=true;
            m.K2.ServiceInstance.SystemName="APP.Core";
            m.Verification.SmokeTestListMethods=false;
            m.Verification.SmartObjectServiceObjects.Add("APP-Work");
            var o=m.K2.SmartObjects;
            o.CreateNew=true;o.ProtectedService=true;o.UpdateExisting=false;o.DeleteRemoved=false;
            var e=new NativeRoleMethod{SmartObject="APP_Core_APP_Work",ServiceObject="APP-Work",Method="Execute"};
            e.Roles["AccessSubmit"]="APP.Staff";
            o.NativeRoleMethods.Add(e);
            var map=new SmartObjectSystemValueMapping{SmartObject=e.SmartObject,Target="Caller",Value="ConnectedUserFQN",Method="Execute"};
            o.SystemValueMappings.Add(map);
            NativeRoleMethod.Validate(m);
            Action invalid=delegate(){
                var blocked=false;
                try{NativeRoleMethod.Validate(m);}catch(CliException){blocked=true;}
                Assert(blocked,"Guarded publication rejected unsafe mutation");
            };
            map.Target="Client";invalid();map.Target="Caller";
            e.Roles["AccessReview"]="APP.Staff";invalid();
            e.Roles["AccessReview"]="Other.Review";invalid();
            e.Roles.Remove("AccessReview");
            e.FileOutputs.Add("MaskAccessSubmit");invalid();e.FileOutputs.Clear();
            m.Verification.SmokeTestListMethods=true;invalid();m.Verification.SmokeTestListMethods=false;
            o.NativeRoleMethods.Clear();invalid();
        }
        private static void Assert(bool condition, string description)
        {
            if (!condition) throw new Exception("Self-test failed: " + description);
        }
    }
}

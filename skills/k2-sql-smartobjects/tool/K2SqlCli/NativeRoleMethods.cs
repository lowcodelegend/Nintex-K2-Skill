using System;
using System.IO;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using SourceCode.SmartObjects.Management;

namespace K2SqlCli
{
    // Dedicated service, explicitly selected procedures only. No temporary raw CRUD generation.
    public sealed class NativeRoleMethod
    {
        public string SmartObject { get; set; }
        public string ServiceObject { get; set; }
        public string Method { get; set; }
        public Dictionary<string,string> Roles { get; set; }
        public List<string> FileInputs { get; set; }
        public List<string> FileOutputs { get; set; }
        public NativeRoleMethod()
        {
            Method="List";
            Roles=new Dictionary<string,string>();
            FileInputs=new List<string>();FileOutputs=new List<string>();
        }

        public static void Validate(DeploymentManifest manifest)
        {
            var options=manifest.K2.SmartObjects;
            var methods=options.NativeRoleMethods;
            if(methods==null)throw new CliException("nativeRoleMethods cannot be null.");
            if(methods.Count==0)
            {
                if(File.Exists(manifest.ManifestPath+".protected.xml") || File.Exists(manifest.ManifestPath+".database-id") ||
                   options.ProtectedService)
                    throw new CliException("Missing nativeRoleMethods for a protected publication.");
                return;
            }
            string code=(manifest.Application.RootCategoryPath??"").Split('\\').Last().Split('.')[0];
            if(!Regex.IsMatch(code,@"\A[A-Z]{3,4}\z") || !manifest.K2.ServiceInstance.SystemName.StartsWith(code+".",StringComparison.Ordinal) ||
                !options.ProtectedService || !manifest.Database.CreateIfMissing || !manifest.Database.Name.StartsWith(code+".",StringComparison.Ordinal) ||
                manifest.Verification.SmartObjectServiceObjects.Count != methods.Count ||
                manifest.Verification.SmokeTestListMethods || options.UpdateExisting || options.DeleteRemoved || !options.CreateNew ||
                options.PropertyTypeOverrides.Count!=0 || methods.Count!=options.SystemValueMappings.Count)
                throw new CliException("Dedicated guarded service requires create-only publication, project names, no automatic method calls, inline file fields and a mapping per method.");
            var names=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var sources=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach(var item in methods)
            {
                if(item==null||!Regex.IsMatch(item.SmartObject??"", @"\A"+code+@"_[A-Za-z][A-Za-z0-9_]*\z") ||
                   !Regex.IsMatch(item.ServiceObject??"", @"\A"+code+@"-[A-Za-z][A-Za-z0-9_]*\z") ||
                   !names.Add(item.SmartObject) || !sources.Add(item.ServiceObject) || item.Roles==null || item.Roles.Count>12 ||
                   item.FileInputs==null||item.FileOutputs==null || (item.Method!="List" && item.Method!="Execute") ||
                   item.Roles.Values.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=item.Roles.Count ||
                   item.Roles.Keys.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=item.Roles.Count ||
                   item.FileInputs.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=item.FileInputs.Count ||
                   item.FileOutputs.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=item.FileOutputs.Count ||
                   item.FileInputs.Concat(item.FileOutputs).Any(f=>!Regex.IsMatch(f??"", @"\A[A-Za-z][A-Za-z0-9_]*\z")||
                       Regex.IsMatch(f,"^(Caller|Access|Mask)",RegexOptions.IgnoreCase)) ||
                   !manifest.Verification.SmartObjectServiceObjects.Contains(item.ServiceObject) ||
                   options.SystemValueMappings.Count(x=>x.SmartObject==item.SmartObject&&x.Method==item.Method&&x.Target=="Caller"&&x.Value=="ConnectedUserFQN")!=1)
                    throw new CliException("Declare one uniquely named project procedure and a trusted Caller mapping per guarded SmartObject.");
                foreach(var pair in item.Roles)
                    if(!Regex.IsMatch(pair.Key,@"\AAccess[A-Z][A-Za-z0-9]*\z") ||
                       !Regex.IsMatch(pair.Value??"", @"\A"+code+@"\.[A-Za-z][A-Za-z0-9 -]{1,60}\z") || pair.Value!=pair.Value.Trim())
                        throw new CliException("Map each AccessName parameter to an exact project role.");
            }
        }
    }

    internal sealed partial class K2Manager
    {
        private const string RoleClass="SourceCode.SmartObjects.Services.UserRoleManagerService.URMService";
        private const string SqlClass="SourceCode.SmartObjects.Services.SQL.SqlServerService";
        private string Receipt { get { return _manifest.ManifestPath+".protected.xml"; } }
        private IList<NativeRoleMethod> ProtectedMethods { get { return _manifest.K2.SmartObjects.NativeRoleMethods; } }

        // The service and database are gone. Keep the receipts for audit without blocking a new deployment.
        public void RetireReceipts()
        {
            if(ProtectedMethods.Count==0)return;
            var stamp=".removed-"+DateTime.UtcNow.ToString("yyyyMMddHHmmss");
            foreach(var file in new[]{Receipt,_manifest.ManifestPath+".database-id"})
                if(File.Exists(file))File.Move(file,file+stamp);
        }

        public void CheckProtectedCreation()
        {
            if(ProtectedMethods.Count==0)return;
            if(File.Exists(Receipt)||File.Exists(_manifest.ManifestPath+".database-id")||GetServiceInstanceState()!=null)
                throw new CliException("Existing protected service or receipt. Reconcile before deployment.");
            WithSmartObjectManagementServer(server=>{
                foreach(var entry in ProtectedMethods)
                    if(server.CheckSmartObjectExists(entry.SmartObject))throw new CliException("SmartObject already exists: "+entry.SmartObject);
                return 0;
            });
        }

        private static XElement Display(string text)
        {
            return new XElement("metadata",new XElement("display",new XElement("displayname",text),new XElement("description")),new XElement("service"));
        }
        private static XAttribute Attr(string key,object value){return new XAttribute(key,value);}
        private static XElement Bind(string kind,string value)
        {
            var child=kind=="system"||kind=="value"?new XElement("value",value):new XElement(kind,Attr("name",value));
            return new XElement("mappings",new XElement("mapping",Attr("type",kind),child));
        }
        private static XElement Service(Guid id,string name,string label,string type,int block,XElement obj)
        {
            return new XElement("serviceinstance",Attr("name",name),Attr("guid",id),Attr("type",type),Attr("execblock",block),
                Display(label),new XElement("objects",obj));
        }
        private static XElement ElementNamed(XContainer node,string tag,string name)
        {
            var found=node.Elements(tag).SingleOrDefault(x=>(string)x.Attribute("name")==name);
            if(found==null)throw new CliException("Service schema is missing "+tag+" "+name+".");
            return found;
        }

        private static XElement RoleRead(Guid urm,XElement user,int block,string role,string output)
        {
            var prop=new XElement(ElementNamed(user.Element("properties"),"property","UserNameList"));
            var read=new XElement(ElementNamed(user.Element("methods"),"method","GetRoleUserNames"));
            if((string)read.Attribute("type")!="read" || (string)prop.Attribute("sotype")!="multivalue" ||
               read.Element("parameters").Elements().Count()!=1)throw new CliException("Unexpected URM signature.");
            prop.Add(Bind("property",output));
            ElementNamed(read.Element("parameters"),"parameter","roleName").Add(Bind("value",role));
            return Service(urm,"URMService","User Role Manager",RoleClass,block,
                new XElement("object",Attr("name","User"),Attr("version",""),new XElement(user.Element("metadata")),
                    new XElement("properties",prop),new XElement("methods",read)));
        }
        private XElement ProtectedDefinition(NativeRoleMethod entry,Guid id,Guid sql,Guid urm,XElement user,XElement source)
        {
            var obj=new XElement(source);
            obj.SetAttributeValue("active",null);
            var method=ElementNamed(obj.Element("methods"),"method","List");
            if((string)obj.Attribute("type")!="StoredProc" || (string)method.Attribute("type")!="list" ||
               obj.Element("methods").Elements().Count()!=1)throw new CliException("Guarded SQL procedures require exactly one List method.");
            var props=new XElement("properties");
            var inputs=new XElement("parameters");
            var chain=new XElement("serviceinstances");
            var masked=entry.Roles.Keys.Select(k=>"Mask"+k).ToArray();
            foreach(var field in obj.Element("properties").Elements("property"))
            {
                var name=(string)field.Attribute("name");
                var type=(string)field.Attribute("sotype");
                if(!masked.Contains(name) && Regex.IsMatch(name,"^(Caller$|Mask|Access)",RegexOptions.IgnoreCase))
                    throw new CliException("Unexpected privileged result column: "+name);
                if(masked.Contains(name))type="multivalue";
                if(entry.FileOutputs.Contains(name))type="file";
                field.Add(Bind("property",name));
                props.Add(new XElement("property",Attr("name",name),Attr("type",type),Attr("unique","false"),Attr("system","false"),Attr("required","false"),Display(name)));
            }
            var args=method.Element("parameters");
            ElementNamed(args,"parameter","Caller");
            foreach(var pair in entry.Roles)
            {
                ElementNamed(args,"parameter",pair.Key);
                ElementNamed(props,"property","Mask"+pair.Key);
                chain.Add(RoleRead(urm,user,chain.Elements().Count(),pair.Value,"Mask"+pair.Key));
            }
            foreach(var name in entry.FileOutputs)ElementNamed(props,"property",name);
            foreach(var name in entry.FileInputs)ElementNamed(args,"parameter",name);
            foreach(var arg in args.Elements("parameter"))
            {
                var target=(string)arg.Attribute("name");
                if(target=="Caller")arg.Add(Bind("system","ConnectedUserFQN"));
                else if(entry.Roles.ContainsKey(target))arg.Add(Bind("property","Mask"+target));
                else
                {
                    if(target.StartsWith("Access",StringComparison.OrdinalIgnoreCase)||target.StartsWith("Mask",StringComparison.OrdinalIgnoreCase))
                        throw new CliException("Unbound privileged input: "+target);
                    // SmartForms resolves staged uploads on a File input property. A method
                    // parameter can carry a temporary file reference instead of the payload.
                    if(entry.FileInputs.Contains(target))
                    {
                        if(props.Elements().Any(x=>string.Equals((string)x.Attribute("name"),target,StringComparison.OrdinalIgnoreCase)))
                            throw new CliException("File inputs must have distinct property names: "+target);
                        props.Add(new XElement("property",Attr("name",target),Attr("type","file"),Attr("unique","false"),Attr("system","false"),Attr("required","false"),Display(target)));
                        arg.Add(Bind("property",target));
                        continue;
                    }
                    string type=(string)arg.Attribute("sotype");
                    inputs.Add(new XElement("parameter",Attr("name",target),Attr("type",type),new XElement(arg.Element("metadata"))));
                    arg.Add(Bind("parameter",target));
                }
            }
            var settings=_manifest.K2.ServiceInstance;
            chain.Add(Service(sql,settings.SystemName,settings.DisplayName,SqlClass,chain.Elements().Count(),obj));
            var meta=Display(entry.SmartObject);
            meta.Element("service").Add(new XElement("key",Attr("name","serviceinstance"),sql),new XElement("key",Attr("name","serviceobject"),entry.ServiceObject));
            return new XElement("smartobjectroot",Attr("name",entry.SmartObject),Attr("guid",id),Attr("version","0"),Attr("isextendible","false"),
                Attr("mode","advanced"),Attr("createdfromlocal","false"),meta,new XElement("types",new XElement("type",Attr("name","user"))),props,
                new XElement("methods",new XElement("method",Attr("name",entry.Method),Attr("type","list"),Attr("transaction","continue"),Attr("execblockno","0"),
                    Display(entry.Method),chain,inputs)),XElement.Parse("<defaults><methods><read name=\"\"/><list name=\"List\"/><report name=\"List\"/></methods></defaults>".Replace("List",entry.Method)),new XElement("associations"));
        }
        private void PublishProtected(Guid sql)
        {
            WithSmartObjectManagementServer(server=>{
                // Claim the service before metadata conversion, so an interrupted publication can be retired.
                using(var initial=new FileStream(Receipt,FileMode.CreateNew,FileAccess.Write))
                    new XElement("publication",Attr("service",sql)).Save(initial);
                var service=XDocument.Parse(server.GetServiceExplorer(ServiceExplorerLevel.ServiceInstance))
                    .Descendants("serviceinstance").Single(s=>(string)s.Attribute("name")=="URMService");
                var urm=Guid.Parse((string)service.Attribute("guid"));
                var user=ElementNamed(XElement.Parse(server.GetServiceObjectCollection(urm)),"object","User");
                var sources=XElement.Parse(server.GetServiceObjectCollection(sql));
                var records=ProtectedMethods.Select(entry=>ProtectedDefinition(entry,Guid.NewGuid(),sql,urm,user,
                    ElementNamed(sources,"object",entry.ServiceObject))).ToList();
                var receipt=new XElement("publication",Attr("service",sql),Attr("urm",urm),records.Select(x=>new XElement("object",
                    Attr("name",x.Attribute("name").Value),Attr("id",x.Attribute("guid").Value))));
                using(var stream=new FileStream(Receipt+".next",FileMode.CreateNew,FileAccess.Write))receipt.Save(stream);
                File.Replace(Receipt+".next",Receipt,null);
                foreach(var root in records)
                {
                    server.PublishSmartObject(root.ToString(SaveOptions.DisableFormatting),_manifest.Application.DataCategoryPath);
                    Console.WriteLine("Published guarded method: "+root.Attribute("name").Value+"."+root.Element("methods").Element("method").Attribute("name").Value);
                }
                return 0;
            });
        }
        private void CheckProtected(Guid service,IList<SmartObjectState> items,bool retiring)
        {
            if(ProtectedMethods.Count==0)return;
            var receipt=XElement.Load(Receipt);
            if((Guid)receipt.Attribute("service")!=service || (!retiring && items.Count!=ProtectedMethods.Count))
                throw new CliException("Protected service identity or object count changed.");
            WithSmartObjectManagementServer(server=>{
                foreach(var state in items)
                {
                    var entry=ProtectedMethods.Single(m=>m.SmartObject==state.SystemName);
                    if((Guid)ElementNamed(receipt,"object",state.SystemName).Attribute("id")!=state.Guid)
                        throw new CliException("Foreign SmartObject on protected service.");
                    var root=XElement.Parse(server.GetSmartObjectDefinition(state.Guid));
                    var method=root.Element("methods").Elements("method").Single();
                    var services=method.Element("serviceinstances").Elements().ToArray();
                    var sql=services.Last();
                    var target=sql.Element("objects").Elements("object").Single();
                    var args=target.Element("methods").Elements("method").Single().Element("parameters");
                    var publicInputs=method.Elements("parameters").Elements("parameter").ToArray();
                    if((string)method.Attribute("name")!=entry.Method || (string)method.Attribute("transaction")!="continue" ||
                        services.Length!=entry.Roles.Count+1 || (Guid)sql.Attribute("guid")!=service || (string)sql.Attribute("type")!=SqlClass ||
                        (string)target.Attribute("name")!=entry.ServiceObject || services.Where((s,i)=>(int)s.Attribute("execblock")!=i).Any() ||
                        (string)target.Element("methods").Elements("method").Single().Attribute("name")!="List" ||
                        publicInputs.Length+entry.Roles.Count+entry.FileInputs.Count+1!=args.Elements("parameter").Count() ||
                        publicInputs.Any(p=>Regex.IsMatch((string)p.Attribute("name"),"^(Access|Caller$|Mask)",RegexOptions.IgnoreCase)) ||
                        publicInputs.Any(p=>!XNode.DeepEquals(ElementNamed(args,"parameter",(string)p.Attribute("name")).Element("mappings"),
                            Bind("parameter",(string)p.Attribute("name")))) ||
                        entry.FileInputs.Any(n=>(string)ElementNamed(root.Element("properties"),"property",n).Attribute("type")!="file" ||
                            !XNode.DeepEquals(ElementNamed(args,"parameter",n).Element("mappings"),Bind("property",n))) ||
                        entry.FileOutputs.Any(n=>(string)ElementNamed(root.Element("properties"),"property",n).Attribute("type")!="file") ||
                        !XNode.DeepEquals(ElementNamed(args,"parameter","Caller").Element("mappings"),Bind("system","ConnectedUserFQN")))
                        throw new CliException("Untrusted method shape on "+state.SystemName);
                    foreach(var prop in target.Element("properties").Elements("property"))
                        if(!XNode.DeepEquals(prop.Element("mappings"),Bind("property",(string)prop.Attribute("name"))))
                            throw new CliException("Unexpected result mapping on "+state.SystemName);
                    foreach(var role in entry.Roles)
                    {
                        var alias="Mask"+role.Key;
                        var read=services.Take(services.Length-1).Single(s=>s.Descendants("parameter").Any(p=>
                            (string)p.Attribute("name")=="roleName"&&XNode.DeepEquals(p.Element("mappings"),Bind("value",role.Value))));
                        if((Guid)read.Attribute("guid")!=(Guid)receipt.Attribute("urm") || (string)read.Attribute("type")!=RoleClass ||
                           (string)read.Descendants("method").Single().Attribute("name")!="GetRoleUserNames" ||
                           !XNode.DeepEquals(ElementNamed(read.Descendants("properties").Single(),"property","UserNameList").Element("mappings"),Bind("property",alias)) ||
                           !XNode.DeepEquals(ElementNamed(args,"parameter",role.Key).Element("mappings"),Bind("property",alias)) ||
                           !XNode.DeepEquals(ElementNamed(target.Element("properties"),"property",alias).Element("mappings"),Bind("property",alias)))
                            throw new CliException("Unexpected URM binding on "+state.SystemName);
                    }
                }
                return 0;
            });
        }
    }
}

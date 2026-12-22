using System;
using System.Linq;
using System.Xml.Linq;
using System.Collections.Generic;

namespace K2SmartFormsCli
{
    public sealed class RoleAccess
    {
        [ManifestField(Required=true,Help="List SmartObject returning the caller's roles, one row each, such as CODE_CurrentRoles.")] public string SmartObject { get; set; }
        [ManifestField(Help="List method. Default List. Use GetList for SmartBox.")] public string Method { get; set; }
        [ManifestField(Help="Property holding the role name. Default Name.")] public string RoleProperty { get; set; }
        [ManifestField(Help="Only when the object holds rows for several users. K2 supplies the signed-in user. Omit when the method already resolves the caller.")] public string UserProperty { get; set; }
        [ManifestField(Help="Also show the caller's first role when access is refused. Use for a demo role switcher.")] public bool ShowCurrent { get; set; }
        [ManifestField(Help="Form offered as a button when access is refused. Use an open landing page, allowedRoles [\"*\"].")] public string HomeForm { get; set; }
        public RoleAccess(){Method="List";RoleProperty="Name";}
    }

    internal sealed class RoleSource
    {
        internal string Id,Name,Display,Method,RoleType;
    }

    internal static partial class RuntimeState
    {
        const string GateRole="dlbAccessRole",GateNotice="lblAccessNotice",GateCurrent="lblAccessCurrent",GateCaption="lblAccessCaption",GateHome="btnAccessHome",Checking="Checking access";
        internal static bool Gated(FormDefinition form)
        {
            return form.AllowedRoles!=null && form.AllowedRoles.Count>0 && !form.AllowedRoles.Contains("*");
        }

        internal static void CheckRoles(ApplicationOptions app)
        {
            var access=app.RoleAccess;
            if(access==null)
            {
                var stray=app.Forms.FirstOrDefault(f=>f.AllowedRoles!=null);
                if(stray!=null)throw new CliException(stray.Name+" allowedRoles needs application.roleAccess.");
                return;
            }
            if(string.IsNullOrWhiteSpace(access.SmartObject)||string.IsNullOrWhiteSpace(access.Method)||string.IsNullOrWhiteSpace(access.RoleProperty)||
               access.UserProperty!=null&&string.IsNullOrWhiteSpace(access.UserProperty))
                throw new CliException("application.roleAccess needs smartObject. Omit method, roleProperty and userProperty to use defaults.");
            if(access.HomeForm!=null&&!app.Forms.Any(f=>f.Name==access.HomeForm&&f.AllowedRoles!=null&&f.AllowedRoles.Contains("*")))
                throw new CliException("application.roleAccess.homeForm needs a declared Form with allowedRoles [\"*\"].");
            foreach(var form in app.Forms)
            {
                var roles=form.AllowedRoles;
                if(roles==null||roles.Count==0)
                    throw new CliException(form.Name+" needs allowedRoles because the application checks roles. Use [\"*\"] for a page open to everyone.");
                if(roles.Any(r=>string.IsNullOrWhiteSpace(r)||r.Length>100||r!=r.Trim()||r.Any(char.IsControl))||
                   roles.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=roles.Count||roles.Contains("*")&&roles.Count>1)
                    throw new CliException(form.Name+" allowedRoles needs distinct role names, or only \"*\".");
            }
        }

        // K2 role names carry the solution code and often join words. People see "Letter handlers".
        static string RoleLabel(string role,string code)
        {
            var name=!string.IsNullOrEmpty(code)&&role.StartsWith(code+".",StringComparison.Ordinal)?role.Substring(code.Length+1):role;
            return System.Text.RegularExpressions.Regex.Replace(name,"(?<=[a-z])[A-Z](?=[a-z])",m=>" "+m.Value.ToLowerInvariant());
        }

        static string Refusal(FormDefinition form,string code)
        {
            var names=form.AllowedRoles.Select(r=>RoleLabel(r,code)).ToList();
            var text=names.Count==1?names[0]:string.Join(", ",names.Take(names.Count-1))+" or "+names.Last();
            return "You do not have access to this page. It is for "+text+".";
        }

        static XElement RoleRead(RoleAccess access,RoleSource source,IEnumerable<string> allowed,string target,string targetName)
        {
            var properties=new XElement("Properties",P("Location","Form"),
                new XElement("Property",new XElement("Name","ObjectID"),new XElement("DisplayValue",source.Display),
                    new XElement("NameValue",source.Name),new XElement("Value",source.Id)),P("Method",source.Method));
            if(allowed!=null)
            {
                var space=new XAttribute(XNamespace.Xml+"space","preserve");
                var test=allowed.Select(role=>new XElement("Equals",
                    new XElement("Item",A("SourceType","ObjectProperty"),A("SourceID",access.RoleProperty),A("SourceName",access.RoleProperty),A("DataType",source.RoleType)),
                    new XElement("Item",A("SourceType","Value"),A("DataType","Text"),new XElement("SourceValue",space,role))))
                    .Aggregate((left,right)=>new XElement("Or",left,right));
                properties.AddFirst(new XElement("Property",new XElement("Name","Filter"),
                    new XElement("Value",new XElement("Filter",A("isSimple",allowed.Count()==1?"True":"False"),test).ToString(SaveOptions.DisableFormatting))));
            }
            var user=access.UserProperty;
            return Rule("Action",A("Type","Execute"),A("ExecutionType","Synchronous"),properties,
                user==null?null:new XElement("Parameters",new XElement("Parameter",A("SourceID","CurrentUserFQN"),A("SourceName","CurrentUserFQN"),
                    A("SourceDisplayName","FQN"),A("SourceType","SystemVariable"),A("TargetID",user),A("TargetName",user),A("TargetDisplayName",user),A("TargetType","ObjectProperty"))),
                new XElement("Results",new XElement("Result",A("SourceID",access.RoleProperty),A("SourceName",access.RoleProperty),A("SourceDisplayName",access.RoleProperty),
                    A("SourceType","ObjectProperty"),A("TargetID",target),A("TargetName",targetName),A("TargetDisplayName",targetName),A("TargetType","Control"))));
        }

        static XElement SetText(string id,string name,string value)
        {
            return Rule("Action",A("Type","Transfer"),A("ExecutionType","Synchronous"),new XElement("Properties",P("Location","Form")),
                new XElement("Parameters",new XElement("Parameter",A("SourceID","Sources"),A("SourceType","Value"),A("TargetID",id),A("TargetName",name),
                    A("TargetDisplayName",name),A("TargetType","Control"),new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),value))));
        }

        static XElement ShowControl(XElement form,string id,bool visible)
        {
            return PropertyAction(form,id,"IsVisible",new XElement("Parameter",A("SourceType","Value"),A("SourceID","Sources"),
                new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),visible?"true":"false")));
        }

        static XElement ShowView(XElement item)
        {
            return Rule("Action",A("Type","Transfer"),A("ExecutionType","Synchronous"),A("InstanceID",(string)item.Attribute("ID")),
                new XElement("Properties",P("Location","Form"),P("ViewID",(string)item.Attribute("ViewID"))),
                new XElement("Parameters",new XElement("Parameter",A("SourceType","Value"),A("TargetID","display"),A("TargetType","ViewProperty"),
                    new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),"Show"))));
        }

        static List<XElement> GatedItems(XElement form,FormDefinition spec)
        {
            var names=spec.Views.Concat(spec.Tabs.SelectMany(t=>t.Views)).ToList();
            var items=form.Descendants("Item").Where(i=>i.Attribute("ViewID")!=null&&names.Contains((string)i.Attribute("ViewName"),StringComparer.OrdinalIgnoreCase)).ToList();
            if(items.Count!=names.Distinct(StringComparer.OrdinalIgnoreCase).Count())throw new CliException(spec.Name+" role check found unexpected hosted Views.");
            return items;
        }

        static XElement FindControl(XElement form,string name)
        {
            var hits=form.Element("Controls").Elements("Control").Where(c=>(string)c.Element("Name")==name).ToList();
            if(hits.Count!=1)throw new CliException("Missing role check control "+name+".");
            return hits[0];
        }

        static List<XElement> GateHandlers(XElement form,FormDefinition spec,ApplicationOptions app,RoleSource source)
        {
            string role=(string)FindControl(form,GateRole).Attribute("ID"),notice=(string)FindControl(form,GateNotice).Attribute("ID"),
                current=(string)FindControl(form,GateCurrent).Attribute("ID");
            Func<object[],object,XElement> handler=(actions,condition)=>Rule("Handler",
                new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","form")),condition,new XElement("Actions",actions));
            var denied=new List<object>{SetText(notice,GateNotice,Refusal(spec,app.SolutionCode))};
            if(app.RoleAccess.ShowCurrent)
            {
                denied.Add(RoleRead(app.RoleAccess,source,null,current,GateCurrent));
                denied.Add(ShowControl(form,(string)FindControl(form,GateCaption).Attribute("ID"),true));
                denied.Add(ShowControl(form,current,true));
            }
            if(app.RoleAccess.HomeForm!=null)denied.Add(ShowControl(form,(string)FindControl(form,GateHome).Attribute("ID"),true));
            denied.Add(Rule("Action",A("Type","Exit"),A("ExecutionType","Synchronous"),new XElement("Properties",P("Location","Form"))));
            var blank=new XElement("Conditions",Rule("Condition",new XElement("Properties",P("Location","Form"),P("Name","AdvancedCondition")),
                new XElement("Expressions",new XElement("IsBlank",new XElement("Item",A("SourceType","Control"),A("SourceID",role),
                    A("SourceName",GateRole),A("SourceDisplayName",GateRole),A("DataType","Text"))))));
            var opened=new List<object>{ShowControl(form,notice,false)};
            opened.AddRange(GatedItems(form,spec).Select(ShowView));
            return new List<XElement>{
                handler(new object[]{SetText(role,GateRole,""),RoleRead(app.RoleAccess,source,spec.AllowedRoles,role,GateRole)},null),
                handler(denied.ToArray(),blank),handler(opened.ToArray(),null)};
        }

        // Runs last, so nothing that another feature adds to Init can load before the role is known.
        // Content starts hidden. A failed lookup therefore leaves the page closed.
        internal static string RoleGate(string xml,FormDefinition spec,ApplicationOptions app,RoleSource source,string runtime)
        {
            if(app.RoleAccess==null||!Gated(spec))return xml;
            var doc=XDocument.Parse(xml);
            var form=doc.Descendants("Form").Single();
            foreach(var item in GatedItems(form,spec))
            {
                var control=form.Element("Controls").Elements("Control").Single(c=>(string)c.Attribute("ID")==(string)item.Attribute("ID"));
                var properties=control.Element("Properties");
                if(properties==null){properties=new XElement("Properties");control.Add(properties);}
                properties.Elements("Property").Where(p=>(string)p.Element("Name")=="IsVisible").Remove();
                properties.Add(P("IsVisible","false"));
            }
            var table=Grid(Add(form,"Table","Access Table",P("IsResponsive","true")));
            Action<string,string,object[]> label=(name,type,props)=>Row(form,table,name,new XElement("Control",A("ID",Add(form,type,name,props))));
            label(GateNotice,"DataLabel",new object[]{P("Text",Checking),P("LiteralVal","false")});
            label(GateCurrent,"DataLabel",new object[]{P("LiteralVal","false"),P("IsVisible","false")});
            // Keep the caption and the role on one line.
            var caption=new XElement("Control",A("ID",Add(form,"Label",GateCaption,P("Text","Your current role: "),P("LiteralVal","false"),P("IsVisible","false"))));
            table.Descendants("Cell").Last().AddFirst(caption);
            var home=app.RoleAccess.HomeForm;
            if(home!=null)
            {
                label(GateHome,"Button",new object[]{P("Text",HomeText(home)),P("ButtonStyle","mainaction"),P("IsVisible","false")});
                var id=(string)FindControl(form,GateHome).Attribute("ID");
                var events=FormPreFillRules.BaseState(form).Element("Events");
                events.Add(ControlRuleDefinition.BuildSystemEvent(XNamespace.None,id,"OnClick"),
                    Rule("Event",A("Type","User"),A("SourceID",id),A("SourceType","Control"),A("SourceName",GateHome),A("SourceDisplayName",GateHome),new XElement("Name","OnClick"),
                        new XElement("Properties",P("RuleFriendlyName","When "+HomeText(home)+" is Clicked"),P("Location",spec.Name)),
                        new XElement("Handlers",Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","form")),
                            new XElement("Actions",OpenForm(runtime,home))))));
            }
            label(GateRole,"DataLabel",new object[]{P("LiteralVal","false"),P("IsVisible","false")});
            form.Descendants("Panel").First().Element("Areas").AddFirst(new XElement("Area",A("ID",Add(form,"Area","Access Area")),
                new XElement("Items",new XElement("Item",A("ID",Add(form,"AreaItem","Access Area Item")),new XElement("Canvas",table)))));
            Init(form);
            GateEvent(form).Element("Handlers").AddFirst(GateHandlers(form,spec,app,source));
            return doc.ToString(SaveOptions.DisableFormatting);
        }

        static string HomeText(string form)
        {
            return "Go to "+form.Substring(form.IndexOf('.')+1);
        }

        // Returns the way out of a refused page, or null.
        static XElement HomeEvent(XElement form)
        {
            var button=form.Element("Controls").Elements("Control").SingleOrDefault(c=>(string)c.Element("Name")==GateHome);
            return button==null?null:form.Descendants("Event").SingleOrDefault(e=>(string)e.Attribute("Type")=="User"&&
                (string)e.Attribute("SourceID")==(string)button.Attribute("ID")&&(string)e.Element("Name")=="OnClick");
        }

        static XElement GateEvent(XElement form)
        {
            return form.Descendants("Event").Single(e=>(string)e.Attribute("Type")=="User"&&(string)e.Attribute("SourceType")=="Form"&&(string)e.Element("Name")=="Init");
        }

        // Checks the saved gate, then returns the definition without it for the other verifiers.
        internal static string VerifyRoleGate(string xml,FormDefinition spec,ApplicationOptions app,RoleSource source,string runtime)
        {
            var doc=XDocument.Parse(xml);
            var form=doc.Descendants("Form").Single();
            if(app.RoleAccess==null||!Gated(spec))
            {
                if(form.Element("Controls").Elements("Control").Any(c=>(string)c.Element("Name")==GateRole))throw new CliException(spec.Name+" has an undeclared role check.");
                return xml;
            }
            foreach(var item in GatedItems(form,spec))
            {
                var control=form.Element("Controls").Elements("Control").Single(c=>(string)c.Attribute("ID")==(string)item.Attribute("ID"));
                if(!control.Descendants("Property").Any(p=>(string)p.Element("Name")=="IsVisible"&&string.Equals((string)p.Element("Value"),"false",StringComparison.OrdinalIgnoreCase)))
                    throw new CliException(spec.Name+" must keep "+(string)item.Attribute("ViewName")+" hidden until the role check passes.");
            }
            var expected=GateHandlers(form,spec,app,source);
            var actual=GateEvent(form).Element("Handlers").Elements("Handler").Take(expected.Count).ToList();
            if(actual.Count!=expected.Count)throw new CliException(spec.Name+" is missing its role check.");
            for(int i=0;i<expected.Count;i++)
                if(!GateShape(expected[i]).SequenceEqual(GateShape(actual[i])))throw new CliException(spec.Name+" role check changed at step "+(i+1)+".");
            foreach(var handler in actual)handler.Remove();
            var home=app.RoleAccess.HomeForm;
            var way=HomeEvent(form);
            if((home==null)!=(way==null) || way!=null && (way.Descendants("Action").Count()!=1 ||
               way.Descendants("Parameter").Single(x=>(string)x.Attribute("TargetID")=="BaseURL").Value!=OpenForm(runtime,home).Descendants("SourceValue").Single().Value))
                throw new CliException(spec.Name+" role check has the wrong way back to the landing page.");
            if(way!=null)way.Remove();
            return doc.ToString(SaveOptions.DisableFormatting);
        }

        // Compare what each rule does. K2 may add names, order attributes differently or resolve display text.
        static IEnumerable<string> GateShape(XElement handler)
        {
            foreach(var item in handler.Descendants("Conditions").Descendants("Item"))
                yield return "if "+item.Parent.Name.LocalName+" "+(string)item.Attribute("SourceID");
            foreach(var action in handler.Elements("Actions").Elements("Action"))
            {
                yield return (string)action.Attribute("Type")+" "+(string)action.Attribute("InstanceID");
                foreach(var name in new[]{"ObjectID","Method","ViewID"})
                    yield return name+" "+action.Descendants("Property").Where(p=>(string)p.Element("Name")==name).Select(p=>((string)p.Element("Value")).ToLowerInvariant()).FirstOrDefault();
                var filter=action.Descendants("Property").Where(p=>(string)p.Element("Name")=="Filter").Select(p=>(string)p.Element("Value")).FirstOrDefault();
                if(filter!=null)foreach(var e in XElement.Parse(filter).Descendants().Where(e=>!e.HasElements||e.Name=="Or"))
                    yield return e.Name.LocalName+" "+(string)e.Attribute("SourceID")+" "+e.Value;
                foreach(var p in action.Descendants().Where(e=>e.Name=="Parameter"||e.Name=="Result"))
                    yield return (string)p.Attribute("SourceType")+" "+((string)p.Attribute("SourceType")=="Value"?(string)p.Element("SourceValue"):(string)p.Attribute("SourceID"))+
                        " > "+(string)p.Attribute("TargetType")+" "+(string)p.Attribute("TargetPath")+" "+(string)p.Attribute("TargetID");
            }
        }
    }
}

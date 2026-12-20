using System;
using System.Linq;
using System.Xml.Linq;
using SourceCode.Forms.Management;

namespace K2SmartFormsCli
{
    // The child is an ordinary, independently deployable Form. Transfer only the selected
    // key. Load and Save still require the caller's object and row permissions.
    public sealed class SubformEditor
    {
        public string Source { get; set; }
        public string Target { get; set; }
        public string Key { get; set; }
        public string Heading { get; set; }
        public int Width { get; set; }
        public int Height { get; set; }
        public SubformEditor() { Width=720; Height=540; }

        internal static void Validate(ApplicationOptions app)
        {
            foreach(var parent in app.Forms.Where(f=>f.SubformEditor!=null))
            {
                var edit=parent.SubformEditor;
                var child=app.Forms.FirstOrDefault(f=>f.Name==edit.Target);
                if(child==null || app.Forms.IndexOf(child)>=app.Forms.IndexOf(parent) || child.SubformEditor!=null ||
                   child.Views.Count!=1 || child.Tabs.Count!=0 || child.PreFill.EffectiveEnabled || child.CommandFlow!=null ||
                   child.WorkflowStartButton!=null || child.CompletionButton!=null || child.NavigateToForm!=null ||
                   child.Behaviors.Count!=0 || (child.Connections!=null && child.Connections.Any()) || child.UseCommonHeader==true ||
                   child.UseCommonFooter==true || app.Forms.Count(f=>f.SubformEditor!=null && f.SubformEditor.Target==edit.Target)!=1)
                    throw new CliException("Declare one dedicated single-View editor Form before "+parent.Name+". Disable pre-fill and shared headers there.");
                if(string.IsNullOrWhiteSpace(edit.Key) || edit.Key.Equals("showDebugTables",StringComparison.OrdinalIgnoreCase) ||
                   string.IsNullOrWhiteSpace(edit.Heading) || edit.Heading.Any(c=>c=='<' || c=='>' || char.IsControl(c)) ||
                   edit.Width<300 || edit.Width>1600 || edit.Height<220 || edit.Height>1200)
                    throw new CliException("Set subformEditor key, plain heading and size in pixels on "+parent.Name);
                var list=app.Views.SingleOrDefault(v=>v.Name==edit.Source);
                var detail=app.Views.SingleOrDefault(v=>v.Name==child.Views[0]);
                if(list==null || detail==null || list.ReuseExisting || detail.ReuseExisting ||
                   !parent.Views.Contains(edit.Source) || list.Type!="list" || list.SmartObject!=detail.SmartObject ||
                   string.IsNullOrWhiteSpace(list.DefaultListMethod) || !list.Properties.Contains(edit.Key) ||
                   list.ListSearch!=null || (list.ListSettings!=null && list.ListSettings.MultiSelect==true) ||
                   parent.Behaviors.Contains("load-form-list-click",StringComparer.OrdinalIgnoreCase) ||
                   (parent.Connections!=null && parent.Connections.Any(c=>c.Source==edit.Source && c.Event=="ListClick")))
                    throw new CliException("Use one single-selection list with an unparameterized read and no other ListClick binding on "+parent.Name);
                if(detail.Type!="capture" || detail.LayoutColumns!=4 || detail.Methods.Count!=2 ||
                   !detail.Methods.Contains("Load") || !detail.Methods.Contains("Save") ||
                   !detail.ReadOnlyProperties.Contains(edit.Key) || !detail.Properties.Contains(edit.Key) ||
                   app.Forms.Count(f=>f.Views.Contains(detail.Name,StringComparer.OrdinalIgnoreCase))!=1)
                    throw new CliException("Use a dedicated four-column capture View with Load, Save and a read-only key on "+child.Name);
            }
        }
    }

    internal static partial class RuntimeState
    {
        static string DialogProperty(XElement item,string key)
        {
            var p=item.Element("Properties");
            if(p==null)return null;
            return (string)p.Elements("Property").Where(x=>(string)x.Element("Name")==key).Select(x=>x.Element("Value")).SingleOrDefault();
        }

        internal static string DialogButtons(string xml, ViewDefinition spec, ApplicationOptions app, bool verify)
        {
            var edit=app.Forms.Select(f=>f.SubformEditor).FirstOrDefault(e=>e!=null &&
                app.Forms.Single(t=>t.Name==e.Target).Views.Contains(spec.Name));
            if(edit==null)return xml;
            var doc=XDocument.Parse(xml);
            var v=doc.Descendants("View").Single();
            Func<string,XElement> control=n=>v.Element("Controls").Elements("Control").Single(c=>(string)c.Element("Name")==n);
            var key=ViewPresentationDefinition.FindEditableFieldControl(doc,spec,edit.Key);
            var load=control("Load Button");
            var save=control("Save Button");
            var sid=(string)save.Attribute("ID");
            var kid=(string)key.Attribute("ID");
            if(!verify)
            {
                SetControl(load,"IsVisible","false");
                SetControl(save,"IsVisible","false");
                SetControl(save,"ButtonStyle","mainaction");
                var cancel=Add(v,"Button","Cancel edit",P("Text","Cancel"),P("ButtonStyle","quietaction"));
                var cell=v.Descendants("Cell").Elements("Control").Single(x=>(string)x.Attribute("ID")==sid);
                cell.AddAfterSelf(new XElement("Control",A("ID",cancel)));
                v.Element("Events").Add(Rule("Event",A("Type","User"),A("SourceType","Control"),A("SourceID",kid),
                    A("SourceName",(string)key.Element("Name")),A("SourceDisplayName",(string)key.Element("Name")),new XElement("Name","OnChange"),
                    new XElement("Properties",P("ViewID",(string)v.Attribute("ID")),P("Location","View"),P("RuleFriendlyName","When the record is loaded")),
                    new XElement("Handlers",new[]{true,false}.Select(selected=>Rule("Handler",
                        new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","view")),
                        new XElement("Conditions",NativeCondition("Text",kid,selected?"IsNotBlank":"IsBlank",(string)key.Element("Name"))),
                        new XElement("Actions",PropertyAction(v,sid,"IsVisible",Literal(selected?"true":"false"))))))));
            }
            if(DialogProperty(load,"IsVisible")!="false" || DialogProperty(save,"IsVisible")!="false" ||
               DialogProperty(control("Cancel edit"),"Text")!="Cancel" || !v.Descendants("Event").Any(e=>
                 (string)e.Attribute("SourceID")==kid && (string)e.Element("Name")=="OnChange" &&
                 e.Descendants("Parameter").Any(p=>(string)p.Attribute("TargetPath")==sid && (string)p.Element("SourceValue")=="true")))
                throw new CliException("Editor button state mismatch on "+spec.Name);
            return doc.ToString(SaveOptions.DisableFormatting);
        }

        static XElement DialogEvent(string type,string id,string name,string action,string caption,params object[] context)
        {
            return Rule("Event",A("Type","User"),A("SourceType",type),A("SourceID",id),A("SourceName",name),
                A("SourceDisplayName",name),context,new XElement("Name",action),
                new XElement("Properties",P("RuleFriendlyName",caption),P("Location",name)),
                new XElement("Handlers",Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),
                    P("Location","form")),new XElement("Actions"))));
        }

        internal static string DialogRules(string xml,FormDefinition formSpec,ApplicationOptions app,FormsManager mgr,bool verify)
        {
            var parent=formSpec.SubformEditor!=null;
            var edit=parent?formSpec.SubformEditor:app.Forms.Select(f=>f.SubformEditor).SingleOrDefault(e=>e!=null && e.Target==formSpec.Name);
            if(edit==null)return xml;
            var doc=XDocument.Parse(xml);
            var form=doc.Descendants("Form").Single();
            var events=FormPreFillRules.BaseState(form).Element("Events");
            var view=app.Views.Single(v=>v.Name==(parent?edit.Source:formSpec.Views[0]));
            var vid=mgr.GetView(view.Name).Guid;
            var viewDoc=XDocument.Parse(mgr.GetViewDefinition(vid));
            var instance=(string)form.Descendants("Item").Single(i=>(Guid?)i.Attribute("ViewID")==vid).Attribute("ID");
            var id=vid.ToString();
            var key=edit.Key;
            var field=viewDoc.Descendants("Field").Single(x=>(string)x.Element("Name")==key);
            var fieldId=(string)field.Attribute("ID");
            Func<string,XElement> read=method=>CommandAction("Execute",instance,
                new XElement("Properties",P("Location","View"),P("ViewID",id),P("Method",method)));
            if(parent)
            {
                var child=mgr.GetForm(edit.Target).Guid.ToString();
                if(!verify)
                {
                    var link=Id();
                    var launch=DialogEvent("View",id,view.Name,"ListClick","When a record is selected",A("InstanceID",instance));
                    launch.Element("Properties").Add(P("ViewID",id));
                    var arg=new XElement("Parameter",A("SourceInstanceID",instance),A("SourceID",fieldId),A("SourceType","ViewField"),
                        A("SourceName",key),A("SourceDisplayName",key),A("TargetSubFormID",link),A("TargetType","FormParameter"),
                        A("TargetID",key),A("TargetName",key),A("TargetDisplayName",key));
                    launch.Descendants("Actions").Single().Add(CommandAction("Open",null,A("SubFormID",link),
                        new XElement("Properties",P("Heading",edit.Heading),P("SubformWidth",edit.Width.ToString()),
                            P("SubformHeight",edit.Height.ToString()),P("Location","Form"),P("FormID",child)),
                        new XElement("Parameters",arg)));
                    var closed=DialogEvent("Form",child,edit.Target,"Closed","When the editor closes",A("IsSubForm","True"),A("SubFormID",link));
                    closed.Element("Properties").Add(P("FormID",child));
                    closed.Descendants("Actions").Single().Add(read(view.DefaultListMethod));
                    events.Add(launch,closed);
                }
                var open=events.Elements("Event").Where(e=>(string)e.Element("Name")=="ListClick" &&
                    (string)e.Attribute("SourceID")==id && (string)e.Attribute("InstanceID")==instance)
                    .Descendants("Action").Single(x=>(string)x.Attribute("Type")=="Open");
                var input=open.Descendants("Parameter").Single();
                var subId=(string)open.Attribute("SubFormID");
                var refresh=events.Elements("Event").Single(e=>(string)e.Element("Name")=="Closed" &&
                    (string)e.Attribute("SubFormID")==subId && (string)e.Attribute("SourceID")==child && DialogProperty(e,"FormID")==child)
                    .Descendants("Action").Single();
                if(string.IsNullOrEmpty(subId) || subId==child || DialogProperty(open,"FormID")!=child ||
                   DialogProperty(open,"Heading")!=edit.Heading || DialogProperty(open,"SubformWidth")!=edit.Width.ToString() ||
                   DialogProperty(open,"SubformHeight")!=edit.Height.ToString() || (string)open.Attribute("ExecutionType")!="Synchronous" ||
                   (string)input.Attribute("SourceInstanceID")!=instance || (string)input.Attribute("SourceID")!=fieldId ||
                   (string)input.Attribute("SourceType")!="ViewField" || (string)input.Attribute("TargetSubFormID")!=subId ||
                   (string)input.Attribute("TargetID")!=key || (string)input.Attribute("TargetType")!="FormParameter" ||
                   (string)refresh.Attribute("InstanceID")!=instance || (string)refresh.Attribute("Type")!="Execute" ||
                   DialogProperty(refresh,"ViewID")!=id || DialogProperty(refresh,"Method")!=view.DefaultListMethod)
                    throw new CliException("Subform selection or refresh mismatch on "+formSpec.Name);
            }
            else
            {
                Func<XElement> close=()=>CommandAction("Close",null,new XElement("Properties",P("Location","Form"),P("CloseTarget","Form")));
                var cancelId=(string)viewDoc.Descendants("Control").Single(c=>(string)c.Element("Name")=="Cancel edit").Attribute("ID");
                var save=events.Elements("Event").Where(e=>(string)e.Element("Name")=="OnClick" && (string)e.Attribute("InstanceID")==instance)
                    .Descendants("Action").Single(a=>(string)a.Attribute("Type")=="Execute" && DialogProperty(a,"Method")=="Save");
                if(!verify)
                {
                    if(form.Element("Parameters")==null)form.Add(new XElement("Parameters"));
                    form.Element("Parameters").Add(new XElement("Parameter",A("ID",Id()),A("DataType","Text"),new XElement("Name",key)));
                    var load=read("Load");
                    load.Add(new XElement("Parameters",new XElement("Parameter",A("SourceType","FormParameter"),A("SourceID",key),
                        A("SourceName",key),A("SourceDisplayName",key),A("TargetInstanceID",instance),A("TargetID",key),
                        A("TargetName",key),A("TargetType","ObjectProperty"),A("IsRequired","True"))));
                    var init=FormLayoutDefinition.EnsureFormLifecycleActions(form,"Init","Init","Initializing","When the Form is Initializing");
                    var condition=Rule("Condition",new XElement("Properties",P("Location","Form"),P("Name","AdvancedCondition")),
                        new XElement("Expressions",new XElement("IsNotBlank",new XElement("Item",A("SourceType","FormParameter"),
                            A("SourceID",key),A("SourceName",key),A("SourceDisplayName",key),A("DataType","Text")))));
                    init.Parent.Parent.Add(Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","form")),
                        new XElement("Conditions",condition),new XElement("Actions",load)));
                    save.AddAfterSelf(close());
                    var cancel=DialogEvent("Control",cancelId,"Cancel edit","OnClick","When Cancel is clicked",A("InstanceID",instance));
                    cancel.Element("Properties").Add(P("ViewID",id));
                    cancel.Descendants("Actions").Single().Add(close());
                    events.Add(cancel);
                }
                var loadByKey=events.Elements("Event").Where(e=>(string)e.Element("Name")=="Init" && (string)e.Attribute("SourceType")=="Form")
                    .Descendants("Action").Single(a=>(string)a.Attribute("InstanceID")==instance && DialogProperty(a,"Method")=="Load");
                var arg=loadByKey.Descendants("Parameter").Single();
                var cancelClose=events.Elements("Event").Single(e=>(string)e.Attribute("SourceID")==cancelId &&
                    (string)e.Attribute("InstanceID")==instance && (string)e.Element("Name")=="OnClick" && (string)e.Attribute("Type")=="User")
                    .Descendants("Action").Single();
                if(!loadByKey.Ancestors("Handler").First().Descendants("IsNotBlank").Elements("Item").Any(i=>
                        (string)i.Attribute("SourceType")=="FormParameter" && (string)i.Attribute("SourceID")==key) ||
                   form.Element("Parameters").Elements("Parameter").Count(p=>(string)p.Element("Name")==key)!=1 ||
                   (string)arg.Attribute("SourceType")!="FormParameter" || (string)arg.Attribute("SourceID")!=key ||
                   (string)arg.Attribute("TargetID")!=key || (string)arg.Attribute("TargetInstanceID")!=instance ||
                   (string)arg.Attribute("TargetType")!="ObjectProperty" || DialogProperty(loadByKey,"ViewID")!=id ||
                   !save.ElementsAfterSelf("Action").Take(1).Any(x=>(string)x.Attribute("Type")=="Close" && DialogProperty(x,"CloseTarget")=="Form") ||
                   (string)cancelClose.Attribute("Type")!="Close" || DialogProperty(cancelClose,"CloseTarget")!="Form")
                    throw new CliException("Editor Load, Save or Cancel mismatch on "+formSpec.Name);
            }
            return doc.ToString(SaveOptions.DisableFormatting);
        }
    }
}

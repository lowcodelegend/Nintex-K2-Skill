using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    // List settings belong to the shared View. Collapse and initial state belong to the Form instance.
    public sealed class ListSettings
    {
        public string ToolbarLabel { get; set; }
        public bool? Filtering { get; set; }
        public bool? Paging { get; set; }
        public int? PageSize { get; set; }
        public bool EditOnDoubleClick { get; set; }
        public bool? MultiSelect { get; set; }

        internal static void Validate(ViewDefinition v)
        {
            var o = v.ListSettings;
            if (o == null) return;
            if ((v.Type != "list" && v.Type != "capture-list") || v.ReuseExisting)
                throw new CliException("listSettings requires an owned List or editable List View: " + v.Name);
            if (o.Paging == false && o.PageSize.HasValue)
                throw new CliException("Omit pageSize when paging is disabled on " + v.Name);
            if (o.PageSize < 1 || o.PageSize > 9999)
                throw new CliException("pageSize must be between 1 and 9999 on " + v.Name);
            if (o.ToolbarLabel != null)
            {
                if (v.Type!="list" || string.IsNullOrWhiteSpace(o.ToolbarLabel)) throw new CliException("Use toolbarLabel on a read-only list.");
                if (!v.Options.Contains("toolbar",StringComparer.OrdinalIgnoreCase)) v.Options.Add("toolbar");
            }
            if (o.EditOnDoubleClick && (v.Type!="capture-list" || !v.Options.Contains("editable") || !v.Options.Contains("toolbar") || o.MultiSelect==true))
                throw new CliException("editOnDoubleClick needs an editable capture-list with an Edit button and single selection.");
            if (!o.EditOnDoubleClick && o.ToolbarLabel==null && !o.Paging.HasValue && !o.PageSize.HasValue && !o.Filtering.HasValue && !o.MultiSelect.HasValue)
                throw new CliException("Empty listSettings on " + v.Name);
        }

        internal static void Apply(XDocument xml, ViewDefinition v, bool verify)
        {
            var o = v.ListSettings;
            if (o == null) return;
            Validate(v);
            var roots = xml.Descendants().Where(c => c.Name.LocalName == "Control" && (string)c.Attribute("Type") == "View").ToArray();
            if (roots.Length != 1) throw new CliException("Expected one List View root on " + v.Name);
            var root = roots[0];
            XNamespace ns = root.Name.Namespace;
            var props = root.Element(ns+"Properties");
            if (props == null) throw new CliException("Missing View properties on " + v.Name);
            // Designer removes FilterDisplay and PageSize for unchecked options. A zero page size is not equivalent.
            if (o.Filtering.HasValue) Set(props, v, "FilterDisplay", o.Filtering.Value ? "true" : null, verify);
            if (o.Paging.HasValue || o.PageSize.HasValue)
                Set(props, v, "PageSize", o.Paging == false ? null : (o.PageSize ?? 10).ToString(CultureInfo.InvariantCulture), verify);
            if (o.MultiSelect.HasValue || o.EditOnDoubleClick) Set(props, v, "MultiSelectAllowed", o.MultiSelect==true ? "true" : "false", verify);
            if (o.EditOnDoubleClick) Inline(xml, v, verify);
        }

        // Standard K2 editable lists may have an empty Added row before the first double-click.
        // Cancel just that initial entry after the first read. Never discard a live edit on selection.
        private static void Inline(XDocument doc, ViewDefinition spec, bool verify)
        {
            var view=doc.Descendants("View").Single();
            // The K2 generator adds Create/Delete, including their Save mappings, even when
            // Methods contains just GetList and Save. Remove the whole omitted command.
            if(!spec.Options.Contains("all-methods",StringComparer.OrdinalIgnoreCase))
            {
                foreach(var op in new[]{new {Verb="Create",State="Added",Button="Add ToolBar Button",Command="AddItem"},
                    new {Verb="Delete",State="Removed",Button="Delete ToolBar Button",Command="RemoveItem"}})
                {
                    var active=spec.Methods.Contains(op.Verb,StringComparer.OrdinalIgnoreCase);
                    var controls=view.Element("Controls").Elements("Control").Where(x=>(string)x.Element("Name")==op.Button).ToArray();
                    var writes=view.Descendants("Action").Where(a=>(string)a.Attribute("ItemState")==op.State).ToArray();
                    var commands=view.Descendants("Action").Where(a=>a.Elements("Properties").Elements("Property")
                        .Any(p=>(string)p.Element("Name")=="Method" && (string)p.Element("Value")==op.Command)).ToArray();
                    if(!active && !verify)
                    {
                        foreach(var ctl in controls)
                        {
                            var id=(string)ctl.Attribute("ID");
                            view.Descendants("Cell").Elements("Control").Where(n=>(string)n.Attribute("ID")==id).Remove();
                            view.Element("Events").Elements("Event").Where(e=>(string)e.Attribute("SourceID")==id).Remove();
                            ctl.Remove();
                        }
                        writes.Remove();
                    }
                    else if(controls.Length!=(active?1:0) || writes.Length!=(active?1:0) || commands.Length!=(active?1:0) ||
                        (active && !writes[0].Descendants("Property").Any(p=>(string)p.Element("Name")=="Method" && (string)p.Element("Value")==op.Verb)))
                        throw new CliException("Unexpected "+op.Verb+" command or Save binding on "+spec.Name);
                }
            }
            var events=view.Element("Events").Elements("Event").Where(e=>(string)e.Attribute("Type")=="User").ToList();
            Func<XElement,string,string> prop=(el,k)=>(string)el.Elements("Properties").Elements("Property")
                .Where(p=>(string)p.Element("Name")==k).Elements("Value").FirstOrDefault();
            Func<XElement,string,bool> action=(a,m)=>(string)a.Attribute("Type")=="List" && prop(a,"Method")==m && prop(a,"ViewID")==view.Attribute("ID").Value;
            Func<string,string,bool> handles=(evt,method)=>events.Count(e=>(string)e.Element("Name")==evt &&
                e.Descendants("Action").Count(a=>action(a,method))==1)==1;
            if(!handles("ListDoubleClick","EditItem") || !handles("ListItemChanged","AcceptItem") ||
                !events.Any(e=>(string)e.Element("Name")=="OnClick" && e.Descendants("Action").Any(a=>action(a,"EditItem"))) ||
                !events.Any(e=>(string)e.Element("Name")=="OnClick" && e.Descendants("Action").Any(a=>
                    (string)a.Attribute("ItemState")=="Changed" && (string)a.Attribute("Type")=="Execute" &&
                    spec.Methods.Contains(prop(a,"Method")))))
                throw new CliException("Check double-click, Edit, Accept and Save for "+spec.Name);
            var reads=events.Where(e=>(string)e.Element("Name")=="Init").Descendants("Action").Where(a=>
                (string)a.Attribute("Type")=="Execute" && prop(a,"Method")==spec.DefaultListMethod).ToArray();
            if(reads.Length!=1)throw new CliException("Use a standalone editable list with one initial read on "+spec.Name);
            var first=reads[0];
            if(!verify)
            {
                var reset=new XElement(events.SelectMany(e=>e.Descendants("Action")).First(a=>action(a,"EditItem")));
                reset.SetAttributeValue("ID",Guid.NewGuid());
                reset.SetAttributeValue("DefinitionID",Guid.NewGuid());
                var method=reset.Element("Properties").Elements("Property").Single(p=>(string)p.Element("Name")=="Method");
                foreach(var el in method.Elements().Where(e=>e.Name.LocalName!="Name"))el.Value="CancelItem";
                first.AddAfterSelf(reset);
            }
            var next=first.ElementsAfterSelf("Action").FirstOrDefault();
            if(next==null || !action(next,"CancelItem") || (string)next.Attribute("ExecutionType")!="Synchronous")
                throw new CliException("Missing initial draft reset on "+spec.Name);
        }

        private static void Set(XElement props, ViewDefinition view, string name, string value, bool verify)
        {
            XNamespace ns = props.Name.Namespace;
            var matches = props.Elements(ns+"Property").Where(p => string.Equals((string)p.Element(ns+"Name"), name,
                StringComparison.OrdinalIgnoreCase)).ToArray();
            if (matches.Length > 1) throw new CliException("Ambiguous " + name + " on " + view.Name);
            var old = matches.SingleOrDefault();
            if (verify)
            {
                if (value == null ? old != null : old == null || !string.Equals((string)old.Element(ns+"Value"), value, StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Unexpected " + name + " on " + view.Name);
                return;
            }
            if (value == null) { if (old != null) old.Remove(); return; }
            if (old == null) props.Add(new XElement(ns+"Property",new XElement(ns+"Name",name),new XElement(ns+"Value",value)));
            else
            {
                old.SetElementValue(ns+"Value", value);
                foreach (var key in new[]{"DisplayValue","NameValue"}) if (old.Element(ns+key) != null) old.Element(ns+key).Value = value;
            }
        }
    }

    public sealed class ViewInstanceSettings
    {
        public bool? Collapsible { get; set; }
        public bool? Collapsed { get; set; }

        internal static void Validate(FormDefinition f)
        {
            if (f.ViewSettings == null) f.ViewSettings = new Dictionary<string,ViewInstanceSettings>();
            var keys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var pair in f.ViewSettings)
            {
                var o = pair.Value;
                if (!keys.Add(pair.Key) || !f.Views.Contains(pair.Key,StringComparer.OrdinalIgnoreCase) || o == null ||
                    (!o.Collapsed.HasValue && !o.Collapsible.HasValue))
                    throw new CliException("Check viewSettings for " + pair.Key + " on " + f.Name);
                if (o.Collapsed == true && o.Collapsible == false)
                    throw new CliException("A collapsed View needs a way to expand on " + f.Name + ": " + pair.Key);
                if (f.UntitledViews.Keys.Contains(pair.Key,StringComparer.OrdinalIgnoreCase) && (o.Collapsed == true || o.Collapsible == true))
                    throw new CliException("Give collapsible Views a visible title on " + f.Name + ": " + pair.Key);
            }
        }

        internal static IEnumerable<KeyValuePair<string,string>> Properties(FormDefinition f, string name)
        {
            var o = f.ViewSettings == null ? null : f.ViewSettings.FirstOrDefault(s =>
                string.Equals(s.Key,name,StringComparison.OrdinalIgnoreCase)).Value;
            var untitled = f.UntitledViews != null && f.UntitledViews.Keys.Contains(name,StringComparer.OrdinalIgnoreCase);
            if (!untitled && o == null) yield break;
            if (untitled || o.Collapsible.HasValue || o.Collapsed == true)
                yield return new KeyValuePair<string,string>("IsCollapsible", (untitled || o.Collapsible == false) ? "false" : "true");
            if (untitled || o.Collapsed.HasValue || o.Collapsible == false)
                yield return new KeyValuePair<string,string>("DefaultCollapsed", (!untitled && o.Collapsed == true) ? "true" : "false");
        }
    }
}

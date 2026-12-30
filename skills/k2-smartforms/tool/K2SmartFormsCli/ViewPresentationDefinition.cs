using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    internal static class ViewPresentationDefinition
    {
        public static string Apply(string xml, ViewDefinition view, bool master, bool detail)
        {
            var document = XDocument.Parse(xml, LoadOptions.PreserveWhitespace);
            ApplyEditableListDefaults(document, view);
            ListSettings.Apply(document, view, false);
            SelectionColumns(document,view,false);
            ApplyResponsiveTable(document, view);
            ApplySingleLineInputs(document, view);
            ApplyRequiredInputs(document, view);
            ButtonStyles(document,view,false);
            FieldValidationDefinitionXml.Apply(document, view);
            RewriteHiddenControlMappings(document, view);
            ApplyHiddenProperties(document, view);
            PruneMissingOptionalControlMappings(document, view);
            ApplyPropertyLabels(document, view);
            ApplyColonLabels(document, view);
            if (view.Type == "capture" && !UsesLabelsLeft(view) &&
                (view.Charts == null || view.Charts.Count == 0))
                ApplyLabelAboveTwoColumnLayout(document, view);
            ApplySections(document, view);
            if(view.Type=="capture" && view.LayoutColumns==2 && !UsesLabelsLeft(view) && view.Methods.Count==1 &&
                string.Equals(view.Methods[0],"Create",StringComparison.OrdinalIgnoreCase))
                AlignSingleCreate(document,view);
            ApplyHelp(document, view);
            if (view.Type == "capture" && (view.Charts == null || view.Charts.Count == 0))
            {
                if (view.LayoutColumns == 4) ApplyFourColumnLayout(document, view.Name);
                else ApplyTwoColumnLayout(document, view);
            }
            foreach (var control in document.Descendants().Where(x => x.Name.LocalName == "Control"))
            {
                var type = (string)control.Attribute("Type") ?? string.Empty;
                if (string.Equals(type, "Label", StringComparison.OrdinalIgnoreCase)) SetBold(control);
                var text = PropertyValue(control, "Text") ?? ChildValue(control, "Name") ?? string.Empty;
                var hide = master && IsButtonControl(type);
                hide = hide || detail && IsButtonControl(type) &&
                       (text.StartsWith("Save", StringComparison.OrdinalIgnoreCase) || text.StartsWith("Refresh", StringComparison.OrdinalIgnoreCase));
                if (!hide) continue;
                var properties = control.Elements().FirstOrDefault(x => x.Name.LocalName == "Properties");
                if (properties == null) { properties = new XElement(control.Name.Namespace + "Properties"); control.Add(properties); }
                SetProperty(properties, "IsVisible", "false");
            }
            return document.ToString(SaveOptions.DisableFormatting);
        }

        public static void Verify(string xml, ViewDefinition view, bool master, bool detail)
        {
            var document = XDocument.Parse(xml);
            if (string.Equals(view.Type, "capture-list", StringComparison.OrdinalIgnoreCase))
            {
                VerifyEditableListDefaults(document, view);
                VerifyEditableListStructure(document, view);
            }
            VerifyHiddenProperties(document, view);
            SelectionColumns(document,view,true);
            ListSettings.Apply(document, view, true);
            VerifyNoMissingControlMappings(document, view);
            VerifyPropertyLabels(document, view);
            VerifyResponsiveTable(document, view);
            VerifySingleLineInputs(document, view);
            VerifyRequiredInputs(document, view);
            ButtonStyles(document,view,true);
            FieldValidationDefinitionXml.Verify(document, view);
            VerifySections(document, view);
            VerifyHelp(document, view);
            if (view.Type == "capture" && (view.Charts == null || view.Charts.Count == 0))
            {
                var body = FindBodyGrid(document, view.Name);
                var expected = view.CommandPanel!=null?RuntimeState.PanelColumns(view.CommandPanel):view.LayoutColumns == 4
                    ? new[] { "20%", "30%", "20%", "30%" }
                    : UsesLabelsLeft(view) ? new[] { "40%", "60%" } : new[] { "50%", "50%" };
                var actual = body.Elements().First(x => x.Name.LocalName == "Columns").Elements()
                    .Select(x => (string)x.Attribute("Size") ?? string.Empty).ToArray();
                if (!actual.SequenceEqual(expected, StringComparer.OrdinalIgnoreCase))
                    throw new CliException("View '" + view.Name + "' label/control column widths are " + string.Join("/", actual) + ", expected " + string.Join("/", expected) + ".");
                if(view.CommandPanel!=null) RuntimeState.ComposePanel(document.ToString(SaveOptions.DisableFormatting),view,true);
                else if (!UsesLabelsLeft(view)) VerifyLabelAboveTwoColumnLayout(document, view);
            }
            var labels = document.Descendants().Where(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("Type"), "Label", StringComparison.OrdinalIgnoreCase)).ToList();
            if (labels.Any(x => !IsBold(x))) throw new CliException("View '" + view.Name + "' contains a label that is not bold.");
            if (view.HiddenVariables.Count > 0)
            {
                var debug = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals(ChildValue(x, "Name"), "tblDebug", StringComparison.OrdinalIgnoreCase));
                if (debug == null || !string.Equals(PropertyValue(debug, "IsVisible"), "false", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("View '" + view.Name + "' has no hidden tblDebug variable table.");
                foreach (var variable in view.HiddenVariables)
                    if (!document.Descendants().Any(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("Type"), "DataLabel", StringComparison.OrdinalIgnoreCase) && string.Equals(ChildValue(x, "Name"), variable.Name, StringComparison.OrdinalIgnoreCase)))
                        throw new CliException("View '" + view.Name + "' has no hidden data label '" + variable.Name + "'.");
            }
            var offenders = new List<string>();
            foreach (var control in document.Descendants().Where(x => x.Name.LocalName == "Control"))
            {
                var type = (string)control.Attribute("Type") ?? string.Empty;
                var text = PropertyValue(control, "Text") ?? ChildValue(control, "Name") ?? string.Empty;
                var targeted = master && IsButtonControl(type);
                targeted = targeted || detail && IsButtonControl(type) &&
                           (text.StartsWith("Save", StringComparison.OrdinalIgnoreCase) || text.StartsWith("Refresh", StringComparison.OrdinalIgnoreCase));
                if (targeted && !string.Equals(PropertyValue(control, "IsVisible"), "false", StringComparison.OrdinalIgnoreCase)) offenders.Add(text);
            }
            if (offenders.Count > 0)
                throw new CliException("Master-detail View '" + view.Name + "' exposes persistence buttons that bypass Form orchestration: " + string.Join(", ", offenders.ToArray()));
        }

        private static bool IsButtonControl(string type)
        {
            return !string.IsNullOrWhiteSpace(type) && type.EndsWith("Button", StringComparison.OrdinalIgnoreCase);
        }

        private static bool UsesLabelsLeft(ViewDefinition view)
        {
            return view.Options.Contains("labels-left", StringComparer.OrdinalIgnoreCase);
        }

        internal static void PruneMissingOptionalControlMappings(XDocument document, ViewDefinition view)
        {
            var controls = new HashSet<string>(document.Descendants().Where(x =>
                x.Name.LocalName == "Control" && x.Attribute("Type") != null)
                .Select(x => (string)x.Attribute("ID"))
                .Where(x => !string.IsNullOrWhiteSpace(x)), StringComparer.OrdinalIgnoreCase);
            foreach (var parameter in document.Descendants().Where(x =>
                x.Name.LocalName == "Parameter" &&
                string.Equals((string)x.Attribute("SourceType"), "Control", StringComparison.OrdinalIgnoreCase) &&
                !controls.Contains((string)x.Attribute("SourceID"))).ToList())
            {
                if (string.Equals((string)parameter.Attribute("IsRequired"), "True", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("View '" + view.Name + "' required method input '" +
                        ((string)parameter.Attribute("TargetName") ?? (string)parameter.Attribute("TargetID")) +
                        "' references a removed control. Keep the input visible or supply it with defaultValues.");
                parameter.Remove();
            }
        }

        internal static void RewriteHiddenControlMappings(XDocument document, ViewDefinition view)
        {
            foreach (var property in view.HiddenProperties)
            {
                var field = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Field" &&
                    (string.Equals(ChildValue(x, "FieldName"), property, StringComparison.OrdinalIgnoreCase) ||
                     string.Equals(ChildValue(x, "Name"), property, StringComparison.OrdinalIgnoreCase)));
                if (field == null) continue;
                var fieldId = (string)field.Attribute("ID");
                if (string.IsNullOrWhiteSpace(fieldId)) continue;
                var controlIds = new HashSet<string>(FindFieldControlIds(document, view, property, "hidden rule mapping"),
                    StringComparer.OrdinalIgnoreCase);
                foreach (var parameter in document.Descendants().Where(x =>
                    x.Name.LocalName == "Parameter" &&
                    string.Equals((string)x.Attribute("SourceType"), "Control", StringComparison.OrdinalIgnoreCase) &&
                    controlIds.Contains((string)x.Attribute("SourceID"))))
                {
                    parameter.SetAttributeValue("SourceType", "ViewField");
                    parameter.SetAttributeValue("SourceID", fieldId);
                    parameter.SetAttributeValue("SourceName", ChildValue(field, "Name") ?? property);
                    parameter.SetAttributeValue("SourceDisplayName", ChildValue(field, "FieldDisplayName") ?? property);
                    parameter.Attributes("SourceInstanceID").Remove();
                }
            }
        }

        private static void VerifyNoMissingControlMappings(XDocument document, ViewDefinition view)
        {
            var controls = new HashSet<string>(document.Descendants().Where(x =>
                x.Name.LocalName == "Control" && x.Attribute("Type") != null)
                .Select(x => (string)x.Attribute("ID"))
                .Where(x => !string.IsNullOrWhiteSpace(x)), StringComparer.OrdinalIgnoreCase);
            var missing = document.Descendants().Where(x =>
                x.Name.LocalName == "Parameter" &&
                string.Equals((string)x.Attribute("SourceType"), "Control", StringComparison.OrdinalIgnoreCase) &&
                !controls.Contains((string)x.Attribute("SourceID")))
                .Select(x => (string)x.Attribute("SourceName") ?? (string)x.Attribute("SourceID"))
                .Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            if (missing.Count > 0)
                throw new CliException("View '" + view.Name + "' contains method mappings to removed controls: " +
                    string.Join(", ", missing.ToArray()) + ".");
        }

        private static void ApplyResponsiveTable(XDocument document, ViewDefinition view)
        {
            if (!string.Equals(view.Type, "capture", StringComparison.OrdinalIgnoreCase)) return;
            var grid = FindBodyGrid(document, view.Name);
            if (grid.Attribute("ID") == null) return; // compact synthetic self-test definitions do not model control registries
            var table = FindControlDefinition(document, (string)grid.Attribute("ID"));
            if (table == null || !string.Equals((string)table.Attribute("Type"), "Table", StringComparison.OrdinalIgnoreCase))
                throw new CliException("Generated capture View '" + view.Name + "' has no body Table control definition.");
            var properties = table.Elements().FirstOrDefault(x => x.Name.LocalName == "Properties");
            if (properties == null) { properties = new XElement(table.Name.Namespace + "Properties"); table.Add(properties); }
            SetProperty(properties, "IsResponsive", view.Responsive ? "true" : "false");
        }

        private static void VerifyResponsiveTable(XDocument document, ViewDefinition view)
        {
            if (!string.Equals(view.Type, "capture", StringComparison.OrdinalIgnoreCase)) return;
            var grid = FindBodyGrid(document, view.Name);
            if (grid.Attribute("ID") == null) return;
            var table = FindControlDefinition(document, (string)grid.Attribute("ID"));
            if (table == null || !string.Equals(PropertyValue(table, "IsResponsive"), view.Responsive ? "true" : "false", StringComparison.OrdinalIgnoreCase))
                throw new CliException("View '" + view.Name + "' body Table does not have IsResponsive=" + view.Responsive.ToString().ToLowerInvariant() + ".");
        }

        private static IEnumerable<string> SingleLineProperties(ViewDefinition view)
        {
            return view.SingleLineProperties.Concat(view.Properties.Where(x =>
                x.IndexOf("Email", StringComparison.OrdinalIgnoreCase) >= 0)).Distinct(StringComparer.OrdinalIgnoreCase);
        }

        private static void ApplySingleLineInputs(XDocument document, ViewDefinition view)
        {
            if (!string.Equals(view.Type, "capture", StringComparison.OrdinalIgnoreCase)) return;
            foreach (var property in SingleLineProperties(view))
            {
                var control = FindEditableFieldControl(document, view, property);
                if (string.Equals((string)control.Attribute("Type"), "TextArea", StringComparison.OrdinalIgnoreCase))
                    control.SetAttributeValue("Type", "TextBox");
            }
        }

        private static void VerifySingleLineInputs(XDocument document, ViewDefinition view)
        {
            if (!string.Equals(view.Type, "capture", StringComparison.OrdinalIgnoreCase)) return;
            foreach (var property in SingleLineProperties(view))
                if (!string.Equals((string)FindEditableFieldControl(document, view, property).Attribute("Type"), "TextBox", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("View '" + view.Name + "' single-line property '" + property + "' is not a TextBox.");
        }

        private static void ButtonStyles(XDocument doc,ViewDefinition view,bool verify)
        {
            if(view.Type!="capture" || view.ProjectTitle!=null || !view.SemanticButtons)return;
            var buttons=doc.Descendants("View").Single().Element("Controls").Elements("Control")
                .Where(c=>(string)c.Attribute("Type")=="Button").ToList();
            foreach(var b in buttons)
            {
                var name=(string)b.Element("Name");
                string style;
                switch(name)
                {
                    case "Delete Button": style="destructiveaction";break;
                    case "Cancel Button": case "Clear Button": style="quietaction";break;
                    case "Create Button": case "Save Button": case "Update Button":
                        if(view.Methods.Count!=1)continue;
                        style="mainaction"; break;
                    default:continue;
                }
                if(!verify)
                {
                    if(b.Element("Properties")==null)b.Add(new XElement("Properties"));
                    SetProperty(b.Element("Properties"),"ButtonStyle",style);
                }
                else if(!String.Equals(PropertyValue(b,"ButtonStyle"),style,StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Unexpected native style on "+view.Name+" "+name);
            }
        }

        private static void ApplyRequiredInputs(XDocument document, ViewDefinition view)
        {
            foreach (var property in view.RequiredProperties)
            {
                var control = FindEditableFieldControl(document, view, property);
                var properties = control.Elements().FirstOrDefault(x => x.Name.LocalName == "Properties");
                if (properties == null) { properties = new XElement(control.Name.Namespace + "Properties"); control.Add(properties); }
                SetProperty(properties, "IsRequired", "true");
            }
        }

        private static void VerifyRequiredInputs(XDocument document, ViewDefinition view)
        {
            foreach (var property in view.RequiredProperties)
                if (!string.Equals(PropertyValue(FindEditableFieldControl(document, view, property), "IsRequired"), "true", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("View '" + view.Name + "' required property '" + property + "' is not marked IsRequired.");
        }

        private static void ApplySections(XDocument document, ViewDefinition view)
        {
            if (view.Sections.Count == 0) return;
            var root = document.Descendants().First(x => x.Name.LocalName == "View");
            var controls = root.Elements().First(x => x.Name.LocalName == "Controls");
            var ns = root.Name.Namespace;
            foreach (var section in view.Sections)
            {
                var firstRow = FindPropertyRow(document, view, section.Properties[0]);
                var rowId = NewId(); var cellId = NewId(); var labelId = NewId();
                controls.Add(Control(ns, rowId, "Row", section.Title + " Section Row", null, null));
                controls.Add(Control(ns, cellId, "Cell", section.Title + " Section Cell", null, null));
                controls.Add(Control(ns, labelId, "Label", section.Title + " Section Header", "Text", section.Title));
                XElement sub=null;
                if(!string.IsNullOrWhiteSpace(section.Subtitle))
                {
                    var subId=NewId();
                    var subLabel=Control(ns,subId,"DataLabel",section.Title+" Section Subtitle","Text",section.Subtitle);
                    var props=subLabel.Element(ns+"Properties");
                    SetProperty(props,"LiteralVal","false");
                    SetProperty(props,"WrapText","true");
                    controls.Add(subLabel);
                    sub=new XElement(ns+"Control",new XAttribute("ID",subId));
                }
                firstRow.AddBeforeSelf(new XElement(ns + "Row", new XAttribute("ID", rowId),
                    new XElement(ns + "Cells", new XElement(ns + "Cell", new XAttribute("ID", cellId),
                        new XAttribute("ColumnSpan", view.LayoutColumns == 4 ? "4" : "2"),
                        new XElement(ns + "Control", new XAttribute("ID", labelId))))));
                if(sub!=null)
                {
                    var subRow=NewId();var subCell=NewId();
                    controls.Add(Control(ns,subRow,"Row",section.Title+" Subtitle Row",null,null));
                    controls.Add(Control(ns,subCell,"Cell",section.Title+" Subtitle Cell",null,null));
                    firstRow.AddBeforeSelf(new XElement(ns+"Row",new XAttribute("ID",subRow),
                        new XElement(ns+"Cells",new XElement(ns+"Cell",new XAttribute("ID",subCell),
                            new XAttribute("ColumnSpan",view.LayoutColumns==4?"4":"2"),sub))));
                }
            }
        }

        private static void VerifySections(XDocument document, ViewDefinition view)
        {
            foreach (var section in view.Sections)
            {
                var firstRow = FindPropertyRow(document, view, section.Properties[0]);
                var previous = firstRow.ElementsBeforeSelf().LastOrDefault(x => x.Name.LocalName == "Row");
                if(!string.IsNullOrWhiteSpace(section.Subtitle))
                {
                    var subtitle=previous==null?null:previous.Descendants().Where(x=>x.Name.LocalName=="Control")
                        .Select(x=>FindControlDefinition(document,(string)x.Attribute("ID")))
                        .FirstOrDefault(x=>x!=null && ChildValue(x,"Name")==section.Title+" Section Subtitle");
                    if(subtitle==null || PropertyValue(subtitle,"Text")!=section.Subtitle)
                        throw new CliException("Missing section subtitle "+section.Title);
                    // Existing projects can have both controls in one cell.
                    if(previous.Descendants(previous.Name.Namespace+"Control").Count()==1)
                        previous=previous.ElementsBeforeSelf().LastOrDefault(x=>x.Name.LocalName=="Row");
                }
                if (previous == null || !previous.Descendants().Where(x => x.Name.LocalName == "Control")
                    .Select(x => FindControlDefinition(document, (string)x.Attribute("ID")))
                    .Any(x => x != null && string.Equals((string)x.Attribute("Type"), "Label", StringComparison.OrdinalIgnoreCase) &&
                        string.Equals(PropertyValue(x, "Text"), section.Title, StringComparison.Ordinal)))
                    throw new CliException("View '" + view.Name + "' is missing section header '" + section.Title + "'.");
            }
        }

        private static void ApplyHelp(XDocument document, ViewDefinition view)
        {
            if (view.Help.Count == 0) return;
            var root = document.Descendants().First(x => x.Name.LocalName == "View");
            var controls = root.Elements().First(x => x.Name.LocalName == "Controls");
            var events = root.Elements().FirstOrDefault(x => x.Name.LocalName == "Events");
            if (events == null) { events = new XElement(root.Name.Namespace + "Events"); root.Add(events); }
            foreach (var help in view.Help)
            {
                var row = FindPropertyRow(document, view, help.Property);
                var labelReference = row.Descendants().Where(x => x.Name.LocalName == "Control").First(x =>
                {
                    var definition = FindControlDefinition(document, (string)x.Attribute("ID"));
                    return definition != null && string.Equals((string)definition.Attribute("Type"), "Label", StringComparison.OrdinalIgnoreCase);
                });
                var linkId = NewId();
                var linkName = help.Property + " More Info";
                controls.Add(Control(root.Name.Namespace, linkId, "Button", linkName, "Text", help.LinkText));
                labelReference.AddAfterSelf(new XElement(root.Name.Namespace + "Control", new XAttribute("ID", linkId)));
                events.Add(BuildHelpEvent(root.Name.Namespace, root, linkId, linkName, help));
            }
        }

        private static XElement BuildHelpEvent(XNamespace ns, XElement view, string linkId, string linkName, ViewHelpDefinition help)
        {
            return new XElement(ns + "Event", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                new XAttribute("Type", "User"), new XAttribute("SourceID", linkId), new XAttribute("SourceType", "Control"),
                new XAttribute("SourceName", linkName), new XAttribute("SourceDisplayName", linkName),
                new XElement(ns + "Name", "OnClick"),
                new XElement(ns + "Properties", Property(ns, "ViewID", (string)view.Attribute("ID"))),
                new XElement(ns + "Handlers", new XElement(ns + "Handler", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                    new XElement(ns + "Actions", new XElement(ns + "Action", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                        new XAttribute("Type", "ShowMessage"), new XAttribute("ExecutionType", "Synchronous"),
                        new XElement(ns + "Properties", Property(ns, "Location", "View"), Property(ns, "MessageLocation", "Popup")),
                        new XElement(ns + "Parameters",
                            MessageParameter(ns, "Size", "medium"), MessageParameter(ns, "Type", "info"),
                            MessageParameter(ns, "Title", help.Title), MessageParameter(ns, "Body", help.Body)))))));
        }

        private static XElement MessageParameter(XNamespace ns, string target, string value)
        {
            return new XElement(ns + "Parameter", new XAttribute("SourceID", "Sources"), new XAttribute("SourceType", "Value"),
                new XAttribute("TargetID", target), new XAttribute("TargetName", target), new XAttribute("TargetType", "MessageProperty"),
                new XElement(ns + "SourceValue", new XAttribute(XNamespace.Xml + "space", "preserve"),
                    new XElement(ns + "Source", new XAttribute("SourceType", "Value"), value)));
        }

        private static void VerifyHelp(XDocument document, ViewDefinition view)
        {
            foreach (var help in view.Help)
            {
                var link = document.Descendants().SingleOrDefault(x => x.Name.LocalName == "Control" &&
                    string.Equals((string)x.Attribute("Type"), "Button", StringComparison.OrdinalIgnoreCase) &&
                    string.Equals(ChildValue(x, "Name"), help.Property + " More Info", StringComparison.OrdinalIgnoreCase));
                if (link == null || !string.Equals(PropertyValue(link, "Text"), help.LinkText, StringComparison.Ordinal))
                    throw new CliException("View '" + view.Name + "' is missing the More info button for '" + help.Property + "'.");
                var eventRule = document.Descendants().SingleOrDefault(x => x.Name.LocalName == "Event" &&
                    string.Equals((string)x.Attribute("SourceID"), (string)link.Attribute("ID"), StringComparison.OrdinalIgnoreCase) &&
                    string.Equals(ChildValue(x, "Name"), "OnClick", StringComparison.OrdinalIgnoreCase));
                if (eventRule == null || !eventRule.Descendants().Any(x => x.Name.LocalName == "Action" &&
                    string.Equals((string)x.Attribute("Type"), "ShowMessage", StringComparison.OrdinalIgnoreCase)))
                    throw new CliException("View '" + view.Name + "' help link for '" + help.Property + "' has no popup rule.");
            }
        }

        internal static XElement FindEditableFieldControl(XDocument document, ViewDefinition view, string property)
        {
            var field = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Field" &&
                string.Equals(ChildValue(x, "FieldName"), property, StringComparison.OrdinalIgnoreCase));
            if (field == null) throw new CliException("View '" + view.Name + "' has no field for property '" + property + "'.");
            var fieldId = (string)field.Attribute("ID");
            var candidates = document.Descendants().Where(x => x.Name.LocalName == "Control" &&
                string.Equals((string)x.Attribute("FieldID"), fieldId, StringComparison.OrdinalIgnoreCase) &&
                !new[] { "Label", "DataLabel", "ListDisplay" }.Contains((string)x.Attribute("Type"), StringComparer.OrdinalIgnoreCase)).ToList();
            if (candidates.Count > 1 &&
                string.Equals(view.Type, "capture-list", StringComparison.OrdinalIgnoreCase))
            {
                var layout = GetEditableListLayout(document, view);
                var editControlIds = new HashSet<string>(Cells(layout.Edit)
                    .SelectMany(cell => cell.Elements().Where(x => x.Name.LocalName == "Control"))
                    .Select(x => (string)x.Attribute("ID"))
                    .Where(x => !string.IsNullOrWhiteSpace(x)), StringComparer.OrdinalIgnoreCase);
                candidates = candidates.Where(x =>
                    editControlIds.Contains((string)x.Attribute("ID"))).ToList();
            }
            if (candidates.Count != 1) throw new CliException("View '" + view.Name + "' property '" + property + "' has " + candidates.Count + " editable controls; expected one.");
            return candidates[0];
        }

        private static void ApplyEditableListDefaults(XDocument document, ViewDefinition view)
        {
            if (!string.Equals(view.Type, "capture-list", StringComparison.OrdinalIgnoreCase)) return;

            var viewControl = FindEditableListViewControl(document, view);
            var properties = viewControl.Elements().FirstOrDefault(x => x.Name.LocalName == "Properties");
            if (properties == null) return;
            foreach (var property in properties.Elements().Where(x => x.Name.LocalName == "Property" &&
                string.Equals(ChildValue(x, "Name"), "ShowAddRow", StringComparison.OrdinalIgnoreCase)).ToList())
                property.Remove();
        }

        private static void VerifyEditableListDefaults(XDocument document, ViewDefinition view)
        {
            var viewControl = FindEditableListViewControl(document, view);
            var hasShowAddRow = viewControl.Elements().Where(x => x.Name.LocalName == "Properties")
                .SelectMany(x => x.Elements()).Any(x => x.Name.LocalName == "Property" &&
                    string.Equals(ChildValue(x, "Name"), "ShowAddRow", StringComparison.OrdinalIgnoreCase));
            if (hasShowAddRow)
                throw new CliException("Capture-list View '" + view.Name +
                    "' must disable the editable-list 'Enable Add new row link' setting by omitting the ShowAddRow property.");
        }

        private static XElement FindEditableListViewControl(XDocument document, ViewDefinition view)
        {
            var controls = document.Descendants().Where(x => x.Name.LocalName == "Control" &&
                string.Equals((string)x.Attribute("Type"), "View", StringComparison.OrdinalIgnoreCase)).ToList();
            if (controls.Count != 1)
                throw new CliException("Generated capture-list View '" + view.Name +
                    "' must contain exactly one root View control; found " + controls.Count + ".");
            return controls[0];
        }

        private static void SelectionColumns(XDocument doc, ViewDefinition view, bool verify)
        {
            if(view.SelectionOnly==null || view.SelectionOnly.Count==0)return;
            if(view.Type!="list" || view.SelectionOnly.Except(view.Properties).Any() ||
                !view.Properties.Except(view.SelectionOnly).Any())
                throw new CliException("Selection-only fields require a visible list column on "+view.Name);
            var controls=doc.Descendants("Control").Where(n=>n.Attribute("Type")!=null).ToList();
            foreach(var key in view.SelectionOnly)
            {
                var ids=FindFieldControlIds(doc,view,key,"selection");
                // Caption and value both bind to this field. Use only the data row.
                var values=controls.Where(n=>ids.Contains((string)n.Attribute("ID")) && (string)n.Attribute("Type")!="Label")
                    .Select(n=>(string)n.Attribute("ID")).ToList();
                var cell=doc.Descendants("Cell").Single(n=>n.Elements("Control").Any(t=>values.Contains((string)t.Attribute("ID"))));
                var index=cell.ElementsBeforeSelf("Cell").Count();
                var grid=cell.Ancestors("Control").First(n=>n.Element("Columns")!=null);
                var id=(string)grid.Element("Columns").Elements("Column").ElementAt(index).Attribute("ID");
                var column=controls.Single(n=>(string)n.Attribute("ID")==id && (string)n.Attribute("Type")=="Column");
                var props=column.Element("Properties");
                var visible=props.Elements("Property").FirstOrDefault(n=>(string)n.Element("Name")=="IsVisible");
                if(verify){
                    if(visible==null || !String.Equals((string)visible.Element("Value"),"false",StringComparison.OrdinalIgnoreCase))
                        throw new CliException("Technical column visible on "+view.Name);
                }else{
                    if(visible!=null)visible.Remove();
                    props.Add(new XElement("Property",new XElement("Name","IsVisible"),new XElement("Value","false")));
                }
            }
        }

        // A read-only list keeps one heading row and one data row. Removing a field there removes every column.
        internal static void CheckHiddenProperties(ViewDefinition view)
        {
            if (view.HiddenProperties.Count == 0 || (view.Type != "list" && view.Type != "content")) return;
            throw new CliException("View '" + view.Name + "' is a read-only list. There hiddenProperties would empty the whole list. Use \"selectionOnly\": [" +
                string.Join(", ", view.HiddenProperties.Select(x => "\"" + x + "\"")) + "] on a list View. It hides the column and keeps its value for rules.");
        }

        private static void ApplyHiddenProperties(XDocument document, ViewDefinition view)
        {
            if (string.Equals(view.Type, "capture-list", StringComparison.OrdinalIgnoreCase))
            {
                ApplyEditableListHiddenProperties(document, view);
                VerifyEditableListStructure(document, view);
                return;
            }

            foreach (var property in view.HiddenProperties)
            {
                var controlIds = FindFieldControlIds(document, view, property, "hidden");
                if (string.Equals(view.Type, "capture", StringComparison.OrdinalIgnoreCase) && !UsesLabelsLeft(view))
                {
                    foreach (var cell in document.Descendants().Where(x => x.Name.LocalName == "Cell" &&
                        x.Descendants().Any(reference => reference.Name.LocalName == "Control" &&
                            controlIds.Contains((string)reference.Attribute("ID"), StringComparer.OrdinalIgnoreCase))).ToList())
                    {
                        var row = cell.Parent == null ? null : cell.Parent.Parent;
                        cell.Remove();
                        if (row == null) continue;
                        var remaining = Cells(row);
                        if (remaining.Count == 0) row.Remove();
                        else if (remaining.Count == 1) remaining[0].SetAttributeValue("ColumnSpan", "2");
                    }
                    continue;
                }
                foreach (var row in document.Descendants().Where(x => x.Name.LocalName == "Row" &&
                    x.Descendants().Any(reference => reference.Name.LocalName == "Control" &&
                        controlIds.Contains((string)reference.Attribute("ID"), StringComparer.OrdinalIgnoreCase))).ToList())
                    row.Remove();
            }
        }

        private static void VerifyHiddenProperties(XDocument document, ViewDefinition view)
        {
            foreach (var property in view.HiddenProperties)
            {
                var controlIds = FindFieldControlIds(document, view, property, "hidden");
                if (document.Descendants().Where(x => x.Name.LocalName == "Row").Any(row => row.Descendants().Any(reference => reference.Name.LocalName == "Control" && controlIds.Contains((string)reference.Attribute("ID"), StringComparer.OrdinalIgnoreCase))))
                    throw new CliException("View '" + view.Name + "' hidden property '" + property + "' remains placed in the visible layout.");
            }
        }

        private static void ApplyEditableListHiddenProperties(XDocument document, ViewDefinition view)
        {
            if (view.HiddenProperties.Count == 0) return;

            var layout = GetEditableListLayout(document, view);
            foreach (var property in view.HiddenProperties)
            {
                var controlIds = FindFieldControlIds(document, view, property, "hidden");
                var headerOrdinals = FindCellOrdinals(layout.Header, controlIds);
                var displayOrdinals = FindCellOrdinals(layout.Display, controlIds);
                var editOrdinals = FindCellOrdinals(layout.Edit, controlIds);
                var placedCount = headerOrdinals.Count + displayOrdinals.Count + editOrdinals.Count;

                if (placedCount == 0) continue;
                if (headerOrdinals.Count != 1 || displayOrdinals.Count != 1 || editOrdinals.Count != 1)
                    throw new CliException("Generated capture-list View '" + view.Name + "' hidden property '" + property +
                        "' must have exactly one Header, Display, and Edit placement before it can be hidden.");

                var ordinal = headerOrdinals[0];
                if (displayOrdinals[0] != ordinal || editOrdinals[0] != ordinal)
                    throw new CliException("Generated capture-list View '" + view.Name + "' hidden property '" + property +
                        "' has inconsistent Header, Display, and Edit column ordinals.");

                var headerCells = Cells(layout.Header);
                var displayCells = Cells(layout.Display);
                var footerCells = Cells(layout.Footer);
                var editCells = Cells(layout.Edit);
                var columns = Columns(layout.Grid);
                if (ordinal < 0 || ordinal >= headerCells.Count || ordinal >= displayCells.Count ||
                    ordinal >= footerCells.Count || ordinal >= editCells.Count || ordinal >= columns.Count)
                    throw new CliException("Generated capture-list View '" + view.Name + "' hidden property '" + property +
                        "' resolves outside the shared editable-list column layout.");

                RemovePlacementAndDefinition(headerCells[ordinal], layout.ControlDefinitions);
                RemovePlacementAndDefinition(displayCells[ordinal], layout.ControlDefinitions);
                RemovePlacementAndDefinition(footerCells[ordinal], layout.ControlDefinitions);
                RemovePlacementAndDefinition(editCells[ordinal], layout.ControlDefinitions);
                RemovePlacementAndDefinition(columns[ordinal], layout.ControlDefinitions);
                RecalculateEditableListColumnWidths(document, view, layout);
            }
        }

        private static void VerifyEditableListStructure(XDocument document, ViewDefinition view)
        {
            var layout = GetEditableListLayout(document, view);
            var columns = Columns(layout.Grid);
            var templateRows = new[] { layout.Header, layout.Display, layout.Footer, layout.Edit };
            var cellCounts = templateRows.Select(row => Cells(row).Count).ToList();
            if (cellCounts.Distinct().Count() != 1)
                throw new CliException("Capture-list View '" + view.Name + "' Header, Display, Footer, and Edit rows do not have the same cell count: " +
                    string.Join("/", cellCounts.Select(x => x.ToString(CultureInfo.InvariantCulture)).ToArray()) + ".");
            if (columns.Count != cellCounts[0])
                throw new CliException("Capture-list View '" + view.Name + "' has " + columns.Count +
                    " column placements but " + cellCounts[0] + " cells in each template row.");

            var selectedProperties = view.Options.Contains("all-properties", StringComparer.OrdinalIgnoreCase)
                ? ResolveHeaderPropertyNames(document, view, layout)
                : view.Properties;
            var visibleProperties = selectedProperties.Where(property =>
                !view.HiddenProperties.Contains(property, StringComparer.OrdinalIgnoreCase)).ToList();
            if (columns.Count != visibleProperties.Count)
                throw new CliException("Capture-list View '" + view.Name + "' has " + columns.Count +
                    " visible columns, expected " + visibleProperties.Count + " selected non-hidden properties.");

            foreach (var row in new[] { layout.Header, layout.Display, layout.Edit })
            {
                foreach (var cell in Cells(row))
                {
                    var references = cell.Elements().Where(x => x.Name.LocalName == "Control").ToList();
                    if (references.Count != 1)
                        throw new CliException("Capture-list View '" + view.Name + "' " + TemplateName(row, layout.ControlDefinitions) +
                            " row contains a cell with " + references.Count + " control placements; exactly one is required.");
                }
            }

            var visibleOrdinals = new HashSet<int>();
            foreach (var property in visibleProperties)
            {
                var controlIds = FindFieldControlIds(document, view, property, "selected");
                var headerOrdinals = FindCellOrdinals(layout.Header, controlIds);
                var displayOrdinals = FindCellOrdinals(layout.Display, controlIds);
                var editOrdinals = FindCellOrdinals(layout.Edit, controlIds);
                if (headerOrdinals.Count != 1 || displayOrdinals.Count != 1 || editOrdinals.Count != 1)
                    throw new CliException("Capture-list View '" + view.Name + "' visible property '" + property +
                        "' must have exactly one Header, Display, and Edit placement.");
                if (headerOrdinals[0] != displayOrdinals[0] || headerOrdinals[0] != editOrdinals[0])
                    throw new CliException("Capture-list View '" + view.Name + "' visible property '" + property +
                        "' does not use the same Header, Display, and Edit column ordinal.");
                if (!visibleOrdinals.Add(headerOrdinals[0]))
                    throw new CliException("Capture-list View '" + view.Name + "' has more than one visible property mapped to column ordinal " +
                        headerOrdinals[0] + ".");
            }

            foreach (var property in view.HiddenProperties)
            {
                var controlIds = FindFieldControlIds(document, view, property, "hidden");
                if (FindCellOrdinals(layout.Header, controlIds).Count > 0 ||
                    FindCellOrdinals(layout.Display, controlIds).Count > 0 ||
                    FindCellOrdinals(layout.Edit, controlIds).Count > 0)
                    throw new CliException("Capture-list View '" + view.Name + "' hidden property '" + property +
                        "' remains placed in an editable-list template row.");
            }

            decimal totalWidth = 0m;
            for (var i = 0; i < columns.Count; i++)
            {
                var column = columns[i];
                var columnId = (string)column.Attribute("ID");
                XElement definition;
                if (string.IsNullOrWhiteSpace(columnId) ||
                    !layout.ControlDefinitions.TryGetValue(columnId, out definition) ||
                    !string.Equals((string)definition.Attribute("Type"), "Column", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Capture-list View '" + view.Name + "' column " + i + " has no matching Column control definition.");

                var placementSize = (string)column.Attribute("Size") ?? string.Empty;
                var definitionSize = PropertyValue(definition, "Size") ?? string.Empty;
                if (!string.Equals(placementSize, definitionSize, StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Capture-list View '" + view.Name + "' column " + i +
                        " placement/definition widths disagree: " + placementSize + "/" + definitionSize + ".");
                totalWidth += ParsePercentage(placementSize, view.Name, i);
            }
            if (totalWidth != 100m)
                throw new CliException("Capture-list View '" + view.Name + "' column widths total " +
                    totalWidth.ToString(CultureInfo.InvariantCulture) + "%, expected 100%.");

            foreach (var row in templateRows)
            {
                foreach (var cell in Cells(row))
                {
                    var cellId = (string)cell.Attribute("ID");
                    XElement definition;
                    if (string.IsNullOrWhiteSpace(cellId) ||
                        !layout.ControlDefinitions.TryGetValue(cellId, out definition) ||
                        !string.Equals((string)definition.Attribute("Type"), "Cell", StringComparison.OrdinalIgnoreCase))
                        throw new CliException("Capture-list View '" + view.Name + "' " + TemplateName(row, layout.ControlDefinitions) +
                            " row has a cell without a matching Cell control definition.");
                }
            }
        }

        private static EditableListLayout GetEditableListLayout(XDocument document, ViewDefinition view)
        {
            var grid = FindBodyGrid(document, view.Name);
            var definitions = ControlDefinitions(document, view.Name);
            var rows = grid.Elements().FirstOrDefault(x => x.Name.LocalName == "Rows");
            if (rows == null) throw new CliException("Capture-list View '" + view.Name + "' has no Body Rows collection.");

            var placedRows = rows.Elements().Where(x => x.Name.LocalName == "Row").ToList();
            var header = RowsForTemplate(placedRows, definitions, "Header");
            var display = RowsForTemplate(placedRows, definitions, "Display");
            var footer = RowsForTemplate(placedRows, definitions, "Footer");
            var edit = RowsForTemplate(placedRows, definitions, "Edit");
            RequireSingleTemplateRow(view.Name, "Header", header);
            RequireSingleTemplateRow(view.Name, "data Display", display);
            RequireSingleTemplateRow(view.Name, "Footer", footer);
            RequireSingleTemplateRow(view.Name, "Edit", edit);
            if (placedRows.Count != 4)
                throw new CliException("Capture-list View '" + view.Name +
                    "' Body list layout must contain only the Header, data Display, Footer, and Edit rows; found " + placedRows.Count + " rows.");

            return new EditableListLayout
            {
                Grid = grid,
                Header = header[0],
                Display = display[0],
                Footer = footer[0],
                Edit = edit[0],
                ControlDefinitions = definitions
            };
        }

        private static IDictionary<string, XElement> ControlDefinitions(XDocument document, string viewName)
        {
            var view = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "View");
            var controls = view == null ? null : view.Elements().FirstOrDefault(x => x.Name.LocalName == "Controls");
            if (controls == null) throw new CliException("Generated View '" + viewName + "' has no root Controls collection.");
            return controls.Elements().Where(x => x.Name.LocalName == "Control" && !string.IsNullOrWhiteSpace((string)x.Attribute("ID")))
                .ToDictionary(x => (string)x.Attribute("ID"), StringComparer.OrdinalIgnoreCase);
        }

        private static List<XElement> RowsForTemplate(IEnumerable<XElement> rows, IDictionary<string, XElement> definitions, string template)
        {
            return rows.Where(row => string.Equals(TemplateName(row, definitions), template, StringComparison.OrdinalIgnoreCase)).ToList();
        }

        private static string TemplateName(XElement row, IDictionary<string, XElement> definitions)
        {
            var rowId = (string)row.Attribute("ID");
            XElement definition;
            return !string.IsNullOrWhiteSpace(rowId) && definitions.TryGetValue(rowId, out definition)
                ? PropertyValue(definition, "Template")
                : null;
        }

        private static void RequireSingleTemplateRow(string viewName, string template, IList<XElement> rows)
        {
            if (rows.Count != 1)
                throw new CliException("Capture-list View '" + viewName + "' must contain exactly one " + template +
                    " row in its Body list layout; found " + rows.Count + ".");
        }

        private static List<XElement> Columns(XElement grid)
        {
            var columns = grid.Elements().FirstOrDefault(x => x.Name.LocalName == "Columns");
            return columns == null ? new List<XElement>() : columns.Elements().Where(x => x.Name.LocalName == "Column").ToList();
        }

        private static List<XElement> Cells(XElement row)
        {
            var cells = row.Elements().FirstOrDefault(x => x.Name.LocalName == "Cells");
            return cells == null ? new List<XElement>() : cells.Elements().Where(x => x.Name.LocalName == "Cell").ToList();
        }

        private static List<int> FindCellOrdinals(XElement row, IList<string> controlIds)
        {
            var result = new List<int>();
            var cells = Cells(row);
            for (var i = 0; i < cells.Count; i++)
                if (cells[i].Elements().Any(reference => reference.Name.LocalName == "Control" &&
                    controlIds.Contains((string)reference.Attribute("ID"), StringComparer.OrdinalIgnoreCase)))
                    result.Add(i);
            return result;
        }

        private static List<string> ResolveHeaderPropertyNames(XDocument document, ViewDefinition view, EditableListLayout layout)
        {
            var properties = new List<string>();
            foreach (var cell in Cells(layout.Header))
            {
                var reference = cell.Elements().SingleOrDefault(x => x.Name.LocalName == "Control");
                var controlId = reference == null ? null : (string)reference.Attribute("ID");
                XElement definition;
                if (string.IsNullOrWhiteSpace(controlId) ||
                    !layout.ControlDefinitions.TryGetValue(controlId, out definition) ||
                    string.IsNullOrWhiteSpace((string)definition.Attribute("FieldID")))
                    throw new CliException("Capture-list View '" + view.Name +
                        "' all-properties Header contains a control without a bound View field.");

                var fieldId = (string)definition.Attribute("FieldID");
                var field = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Field" &&
                    string.Equals((string)x.Attribute("ID"), fieldId, StringComparison.OrdinalIgnoreCase) &&
                    !string.IsNullOrWhiteSpace(ChildValue(x, "FieldName")));
                if (field == null)
                    throw new CliException("Capture-list View '" + view.Name + "' all-properties Header field '" +
                        fieldId + "' has no View field definition.");
                properties.Add(ChildValue(field, "FieldName"));
            }
            if (properties.Count != properties.Distinct(StringComparer.OrdinalIgnoreCase).Count())
                throw new CliException("Capture-list View '" + view.Name + "' all-properties Header contains duplicate field placements.");
            return properties;
        }

        private static List<string> FindFieldControlIds(XDocument document, ViewDefinition view, string property, string purpose)
        {
            var controls = document.Descendants().Where(x => x.Name.LocalName == "Control" &&
                x.Attribute("Type") != null && !string.IsNullOrWhiteSpace((string)x.Attribute("ID"))).ToList();
            var field = document.Descendants().Where(x => x.Name.LocalName == "Field" &&
                string.Equals(ChildValue(x, "FieldName"), property, StringComparison.OrdinalIgnoreCase))
                .FirstOrDefault(candidate =>
                {
                    var candidateId = (string)candidate.Attribute("ID");
                    return !string.IsNullOrWhiteSpace(candidateId) && controls.Any(control =>
                        string.Equals((string)control.Attribute("FieldID"), candidateId, StringComparison.OrdinalIgnoreCase));
                });
            if (field == null)
                throw new CliException("View '" + view.Name + "' has no bound field for " + purpose + " property '" + property + "'.");

            var fieldId = (string)field.Attribute("ID");
            var controlIds = controls.Where(x =>
                string.Equals((string)x.Attribute("FieldID"), fieldId, StringComparison.OrdinalIgnoreCase))
                .Select(x => (string)x.Attribute("ID")).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            if (controlIds.Count == 0)
                throw new CliException("View '" + view.Name + "' has no control for " + purpose + " property '" + property + "'.");
            return controlIds;
        }

        private static void RemovePlacementAndDefinition(XElement placement, IDictionary<string, XElement> definitions)
        {
            var id = (string)placement.Attribute("ID");
            placement.Remove();
            XElement definition;
            if (!string.IsNullOrWhiteSpace(id) && definitions.TryGetValue(id, out definition))
            {
                definition.Remove();
                definitions.Remove(id);
            }
        }

        private static void RecalculateEditableListColumnWidths(XDocument document, ViewDefinition view, EditableListLayout layout)
        {
            var columns = Columns(layout.Grid);
            if (columns.Count == 0)
                throw new CliException("Capture-list View '" + view.Name + "' cannot hide every selected property.");
            var baseSize = 100 / columns.Count;
            var remainder = 100 % columns.Count;
            for (var i = 0; i < columns.Count; i++)
                SetColumnSize(document, columns[i], (baseSize + (i < remainder ? 1 : 0)).ToString(CultureInfo.InvariantCulture) + "%", i);
        }

        private static decimal ParsePercentage(string value, string viewName, int ordinal)
        {
            decimal parsed;
            var number = (value ?? string.Empty).Trim();
            if (!number.EndsWith("%", StringComparison.Ordinal) ||
                !decimal.TryParse(number.Substring(0, number.Length - 1), NumberStyles.Number, CultureInfo.InvariantCulture, out parsed))
                throw new CliException("Capture-list View '" + viewName + "' column " + ordinal +
                    " has invalid percentage width '" + value + "'.");
            return parsed;
        }

        private static void ApplyPropertyLabels(XDocument document, ViewDefinition view)
        {
            foreach (var label in view.PropertyLabels)
            {
                var row = FindPropertyRow(document, view, label.Key);
                var labelControl = FindPropertyLabelControl(document, view, label.Key, row);
                if (labelControl == null) throw new CliException("Generated View '" + view.Name + "' has no label control for property '" + label.Key + "'.");
                var properties = labelControl.Elements().FirstOrDefault(x => x.Name.LocalName == "Properties");
                if (properties == null) { properties = new XElement(labelControl.Name.Namespace + "Properties"); labelControl.Add(properties); }
                SetProperty(properties, "Text", EffectivePropertyLabel(view, label.Value));
            }
        }

        private static void VerifyPropertyLabels(XDocument document, ViewDefinition view)
        {
            foreach (var label in view.PropertyLabels)
            {
                var row = FindPropertyRow(document, view, label.Key);
                var labelControl = FindPropertyLabelControl(document, view, label.Key, row);
                var expected = EffectivePropertyLabel(view, label.Value);
                // 0.91 projects kept an extra colon after question labels. Accept existing definitions.
                if (!view.SemanticButtons && labelControl!=null && expected.EndsWith("?",StringComparison.Ordinal) &&
                    PropertyValue(labelControl,"Text")==expected+":")continue;
                if (labelControl == null || !string.Equals(PropertyValue(labelControl, "Text"), expected, StringComparison.Ordinal))
                    throw new CliException("View '" + view.Name + "' property '" + label.Key + "' does not use label '" + expected +
                        "' (found " + (labelControl == null ? "<none>" : ChildValue(labelControl, "Name") + "='" + PropertyValue(labelControl, "Text") + "'") + ").");
            }
        }

        private static string EffectivePropertyLabel(ViewDefinition view, string value)
        {
            if (!view.Options.Contains("colon-labels", StringComparer.OrdinalIgnoreCase) ||
                string.IsNullOrEmpty(value) || value.EndsWith(":", StringComparison.Ordinal) || value.EndsWith("?", StringComparison.Ordinal))
                return value;
            return value + ":";
        }

        private static void ApplyColonLabels(XDocument document, ViewDefinition view)
        {
            if (!view.Options.Contains("colon-labels", StringComparer.OrdinalIgnoreCase)) return;
            foreach (var property in view.Properties.Where(x =>
                !view.HiddenProperties.Contains(x, StringComparer.OrdinalIgnoreCase)))
            {
                var row = FindPropertyRow(document, view, property);
                var label = FindPropertyLabelControl(document, view, property, row);
                if (label == null) continue;
                var text = PropertyValue(label, "Text") ?? ChildValue(label, "DisplayName") ??
                    ChildValue(label, "Name") ?? property;
                if (EffectivePropertyLabel(view,text)==text) continue;
                var properties = label.Elements().FirstOrDefault(x => x.Name.LocalName == "Properties");
                if (properties == null)
                {
                    properties = new XElement(label.Name.Namespace + "Properties");
                    label.Add(properties);
                }
                SetProperty(properties, "Text", text + ":");
            }
        }

        internal static XElement FindPropertyLabelControl(XDocument document, ViewDefinition view, string property, XElement row)
        {
            var field = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Field" &&
                string.Equals(ChildValue(x, "FieldName"), property, StringComparison.OrdinalIgnoreCase));
            if (field == null) throw new CliException("View '" + view.Name + "' has no field for property label '" + property + "'.");
            var fieldId = (string)field.Attribute("ID");
            var labels = row.Descendants().Where(x => x.Name.LocalName == "Control")
                .Select(reference => FindControlDefinition(document, (string)reference.Attribute("ID")))
                .Where(control => control != null && string.Equals((string)control.Attribute("Type"), "Label", StringComparison.OrdinalIgnoreCase)).ToList();
            var bound = labels.Where(x =>
                string.Equals((string)x.Attribute("FieldID"), fieldId, StringComparison.OrdinalIgnoreCase) ||
                string.Equals(PropertyValue(x, "Field"), fieldId, StringComparison.OrdinalIgnoreCase) ||
                string.Equals(ChildValue(x, "Name"), property + " Label", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(ChildValue(x, "Name"), ChildValue(field, "Name") + " Label", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(ChildValue(x, "Name"), ChildValue(field, "FieldDisplayName") + " Label", StringComparison.OrdinalIgnoreCase)).ToList();
            if (bound.Count == 1) return bound[0];
            if (bound.Count == 0 && labels.Count == 1) return labels[0];
            return null;
        }

        internal static XElement FindPropertyRow(XDocument document, ViewDefinition view, string property)
        {
            var field = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Field" && string.Equals(ChildValue(x, "FieldName"), property, StringComparison.OrdinalIgnoreCase));
            if (field == null) throw new CliException("View '" + view.Name + "' has no field for property label '" + property + "'.");
            var fieldId = (string)field.Attribute("ID");
            var control = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("FieldID"), fieldId, StringComparison.OrdinalIgnoreCase));
            var controlId = control == null ? null : (string)control.Attribute("ID");
            var row = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Row" && x.Descendants().Any(reference => reference.Name.LocalName == "Control" && string.Equals((string)reference.Attribute("ID"), controlId, StringComparison.OrdinalIgnoreCase)));
            if (row == null) throw new CliException("View '" + view.Name + "' property '" + property + "' is not placed in the visible layout for label override." +
                (view.Type == "list" ? " On a list, hide a column with selectionOnly instead of hiddenProperties." : ""));
            return row;
        }

        private static XElement FindControlDefinition(XDocument document, string id)
        {
            return document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("ID"), id, StringComparison.OrdinalIgnoreCase) && x.Attribute("Type") != null);
        }

        private static void ApplyFourColumnLayout(XDocument document, string viewName)
        {
            var grid = FindBodyGrid(document, viewName);
            var columns = grid.Elements().First(x => x.Name.LocalName == "Columns");
            var ns = grid.Name.Namespace;
            var existingColumns = columns.Elements().Where(x => x.Name.LocalName == "Column").ToList();
            if (existingColumns.Count != 2) throw new CliException("Generated capture View '" + viewName + "' does not have the expected two-column source layout.");
            SetColumnSize(document, existingColumns[0], "20%", 0);
            SetColumnSize(document, existingColumns[1], "30%", 1);
            var third = new XElement(ns + "Column", new XAttribute("ID", NewId()));
            var fourth = new XElement(ns + "Column", new XAttribute("ID", NewId()));
            columns.Add(third);
            columns.Add(fourth);
            SetColumnSize(document, third, "20%", 2);
            SetColumnSize(document, fourth, "30%", 3);
            var controls = document.Descendants().First(x => x.Name.LocalName == "View").Elements().First(x => x.Name.LocalName == "Controls")
                .Elements().Where(x => x.Name.LocalName == "Control").ToDictionary(x => (string)x.Attribute("ID"), StringComparer.OrdinalIgnoreCase);
            var rows = grid.Elements().First(x => x.Name.LocalName == "Rows");
            XElement pending = null;
            foreach (var current in rows.Elements().Where(x => x.Name.LocalName == "Row").ToList())
            {
                if (!IsFieldPairRow(current, controls) || IsLongFieldRow(current, controls))
                {
                    pending = null;
                    continue;
                }
                if (pending == null) { pending = current; continue; }
                var firstCells = pending.Descendants().First(x => x.Name.LocalName == "Cells");
                foreach (var cell in current.Descendants().First(x => x.Name.LocalName == "Cells").Elements().ToList()) firstCells.Add(cell);
                current.Remove();
                pending = null;
            }
            foreach (var row in rows.Elements().Where(x => x.Name.LocalName == "Row"))
            {
                var cells = row.Descendants().First(x => x.Name.LocalName == "Cells").Elements().ToList();
                if (cells.Count == 2) cells[1].SetAttributeValue("ColumnSpan", "3");
            }
        }

        private static void AlignSingleCreate(XDocument document,ViewDefinition view)
        {
            var controls=document.Descendants("View").Single().Element("Controls");
            var button=controls.Elements("Control").FirstOrDefault(c=>(string)c.Attribute("Type")=="Button" &&
                (string)c.Element("Name")=="Create Button");
            if(button==null)return;
            var grid=FindBodyGrid(document,view.Name);
            var row=grid.Elements("Rows").Elements("Row").SingleOrDefault(r=>r.Descendants("Control")
                .Any(c=>(string)c.Attribute("ID")== (string)button.Attribute("ID")));
            if(row==null || row.Descendants("Control").Count()!=1)return;
            var cells=row.Element("Cells").Elements("Cell").ToList();
            if(cells.Count!=2 || !cells[0].Elements("Control").Any())return;
            var cell=controls.Elements("Control").Single(c=>(string)c.Attribute("ID")== (string)cells[0].Attribute("ID"));
            var style=FormActionAlignment.CellControl("",(string)cell.Attribute("ID"),"Create Cell",FormActionAlignment.Right).Element("Styles");
            cell.Elements("Styles").Remove();
            cell.Add(style);
            cells[0].SetAttributeValue("ColumnSpan","2");
            var empty=controls.Elements("Control").SingleOrDefault(c=>(string)c.Attribute("ID")== (string)cells[1].Attribute("ID"));
            cells[1].Remove();
            if(empty!=null)empty.Remove();
        }

        private static void ApplyTwoColumnLayout(XDocument document, ViewDefinition view)
        {
            var grid = FindBodyGrid(document, view.Name);
            var columns = grid.Elements().First(x => x.Name.LocalName == "Columns").Elements().Where(x => x.Name.LocalName == "Column").ToList();
            if (columns.Count != 2) throw new CliException("Generated capture View '" + view.Name + "' does not have the expected two-column layout.");
            SetColumnSize(document, columns[0], UsesLabelsLeft(view) ? "40%" : "50%", 0);
            SetColumnSize(document, columns[1], UsesLabelsLeft(view) ? "60%" : "50%", 1);
        }

        private static void ApplyLabelAboveTwoColumnLayout(XDocument document, ViewDefinition view)
        {
            if (view.LayoutColumns != 2)
                throw new CliException("Label-above capture View '" + view.Name + "' must use layoutColumns=2.");
            var grid = FindBodyGrid(document, view.Name);
            var rows = grid.Elements().First(x => x.Name.LocalName == "Rows");
            var root = document.Descendants().First(x => x.Name.LocalName == "View");
            var controlsElement = root.Elements().First(x => x.Name.LocalName == "Controls");
            var controls = controlsElement.Elements().Where(x =>
                x.Name.LocalName == "Control" && !string.IsNullOrWhiteSpace((string)x.Attribute("ID")))
                .ToDictionary(x => (string)x.Attribute("ID"), StringComparer.OrdinalIgnoreCase);

            var propertyByControl = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (var property in view.Properties.Where(x =>
                !view.HiddenProperties.Contains(x, StringComparer.OrdinalIgnoreCase)))
                foreach (var controlId in FindFieldControlIds(document, view, property, "label-above layout"))
                    propertyByControl[controlId] = property;

            var fieldCells = new List<LabelAboveFieldCell>();
            foreach (var row in rows.Elements().Where(x => x.Name.LocalName == "Row").ToList())
            {
                foreach (var cell in Cells(row).ToList())
                {
                    var property = cell.Descendants().Where(x => x.Name.LocalName == "Control")
                        .Select(x => (string)x.Attribute("ID"))
                        .Where(x => !string.IsNullOrWhiteSpace(x) && propertyByControl.ContainsKey(x))
                        .Select(x => propertyByControl[x]).FirstOrDefault();
                    if (property == null) continue;
                    fieldCells.Add(new LabelAboveFieldCell
                    {
                        Cell = cell,
                        Property = property,
                        Section = SectionIndex(view, property),
                        Long = CellContainsLongInput(cell, controls)
                    });
                    cell.Remove();
                }
                if (Cells(row).Count == 0) row.Remove();
            }

            var anchor = rows.Elements().FirstOrDefault(x => x.Name.LocalName == "Row");
            XElement pending = null;
            var pendingSection = int.MinValue;
            var pendingCount = 0;
            foreach (var fieldCell in fieldCells.OrderBy(f=>view.Properties.FindIndex(p=>String.Equals(p,f.Property,StringComparison.OrdinalIgnoreCase))))
            {
                if (fieldCell.Long)
                {
                    pending = null;
                    pendingCount = 0;
                    fieldCell.Cell.SetAttributeValue("ColumnSpan", "2");
                    InsertLabelAboveRow(rows, anchor, controlsElement, fieldCell.Cell);
                    continue;
                }
                if (pending == null || pendingCount == 2 || pendingSection != fieldCell.Section)
                {
                    pending = InsertLabelAboveRow(rows, anchor, controlsElement, null);
                    pendingSection = fieldCell.Section;
                    pendingCount = 0;
                }
                fieldCell.Cell.Attributes("ColumnSpan").Remove();
                pending.Elements().Single(x => x.Name.LocalName == "Cells").Add(fieldCell.Cell);
                pendingCount++;
            }
        }

        private static XElement InsertLabelAboveRow(XElement rows, XElement anchor, XElement controls, XElement cell)
        {
            var ns = rows.Name.Namespace;
            var rowId = NewId();
            var row = new XElement(ns + "Row", new XAttribute("ID", rowId), new XElement(ns + "Cells"));
            if (cell != null) row.Elements().Single(x => x.Name.LocalName == "Cells").Add(cell);
            if (anchor == null) rows.Add(row); else anchor.AddBeforeSelf(row);
            controls.Add(Control(ns, rowId, "Row", "Label Above Row " + rowId, null, null));
            return row;
        }

        private static int SectionIndex(ViewDefinition view, string property)
        {
            for (var i = 0; i < view.Sections.Count; i++)
                if (view.Sections[i].Properties.Contains(property, StringComparer.OrdinalIgnoreCase))
                    return i;
            return -1;
        }

        private static bool CellContainsLongInput(XElement cell, IDictionary<string, XElement> controls)
        {
            foreach (var id in cell.Descendants().Where(x => x.Name.LocalName == "Control")
                .Select(x => (string)x.Attribute("ID")))
            {
                XElement control;
                if (string.IsNullOrWhiteSpace(id) || !controls.TryGetValue(id, out control)) continue;
                var type = (string)control.Attribute("Type") ?? string.Empty;
                if (type.IndexOf("Area", StringComparison.OrdinalIgnoreCase) >= 0 ||
                    type.IndexOf("File", StringComparison.OrdinalIgnoreCase) >= 0)
                    return true;
            }
            return false;
        }

        private static void VerifyLabelAboveTwoColumnLayout(XDocument document, ViewDefinition view)
        {
            var controls = document.Descendants().Where(x =>
                x.Name.LocalName == "Control" && x.Attribute("Type") != null &&
                !string.IsNullOrWhiteSpace((string)x.Attribute("ID")))
                .ToDictionary(x => (string)x.Attribute("ID"), StringComparer.OrdinalIgnoreCase);
            var propertyCells = new Dictionary<string, XElement>(StringComparer.OrdinalIgnoreCase);
            foreach (var property in view.Properties.Where(x =>
                !view.HiddenProperties.Contains(x, StringComparer.OrdinalIgnoreCase)))
            {
                var ids = FindFieldControlIds(document, view, property, "label-above verification");
                var cells = document.Descendants().Where(x => x.Name.LocalName == "Cell" &&
                    x.Descendants().Any(reference => reference.Name.LocalName == "Control" &&
                        ids.Contains((string)reference.Attribute("ID"), StringComparer.OrdinalIgnoreCase))).ToList();
                if (cells.Count != 1)
                    throw new CliException("View '" + view.Name + "' property '" + property +
                        "' has " + cells.Count + " label-above cells; expected one.");
                var labels = cells[0].Descendants().Where(x => x.Name.LocalName == "Control")
                    .Select(x =>
                    {
                        XElement control;
                        return controls.TryGetValue((string)x.Attribute("ID"), out control) ? control : null;
                    })
                    .Where(x => x != null &&
                        string.Equals((string)x.Attribute("Type"), "Label", StringComparison.OrdinalIgnoreCase)).ToList();
                if (labels.Count != 1)
                    throw new CliException("View '" + view.Name + "' property '" + property +
                        "' must place exactly one Label above its control in the same cell.");
                if (view.Options.Contains("colon-labels", StringComparer.OrdinalIgnoreCase) &&
                    !(PropertyValue(labels[0], "Text") ?? string.Empty).EndsWith(":", StringComparison.Ordinal) &&
                    !(PropertyValue(labels[0], "Text") ?? string.Empty).EndsWith("?", StringComparison.Ordinal))
                    throw new CliException("View '" + view.Name + "' property '" + property +
                        "' label needs a colon or question mark.");
                propertyCells[property] = cells[0];
            }

            foreach (var row in FindBodyGrid(document, view.Name).Descendants()
                .Where(x => x.Name.LocalName == "Row"))
            {
                var properties = propertyCells.Where(x => x.Value.Parent != null &&
                    object.ReferenceEquals(x.Value.Parent.Parent, row)).Select(x => x.Key).ToList();
                if (properties.Count > 2)
                    throw new CliException("View '" + view.Name + "' label-above row contains more than two fields.");
                if (properties.Select(x => SectionIndex(view, x)).Distinct().Count() > 1)
                    throw new CliException("View '" + view.Name + "' label-above row crosses a section boundary.");
                foreach (var property in properties)
                    if (CellContainsLongInput(propertyCells[property], controls) &&
                        !string.Equals((string)propertyCells[property].Attribute("ColumnSpan"), "2", StringComparison.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' long field '" + property +
                            "' must span both label-above columns.");
            }
        }

        internal static void SetColumnSize(XDocument document, XElement column, string size, int index)
        {
            column.SetAttributeValue("Size", size);
            var root = document.Descendants().First(x => x.Name.LocalName == "View");
            var controls = root.Elements().First(x => x.Name.LocalName == "Controls");
            var id = (string)column.Attribute("ID");
            var control = controls.Elements().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("ID"), id, StringComparison.OrdinalIgnoreCase));
            if (control == null)
            {
                controls.Add(Control(root.Name.Namespace, id, "Column", "Column" + index + " Column", "Size", size));
                return;
            }
            var properties = control.Elements().FirstOrDefault(x => x.Name.LocalName == "Properties");
            if (properties == null) { properties = new XElement(root.Name.Namespace + "Properties"); control.Add(properties); }
            SetProperty(properties, "Size", size);
        }

        internal static void SetBold(XElement control)
        {
            var ns = control.Name.Namespace;
            var styles = control.Elements().FirstOrDefault(x => x.Name.LocalName == "Styles");
            if (styles == null)
            {
                styles = new XElement(ns + "Styles");
                var properties = control.Elements().FirstOrDefault(x => x.Name.LocalName == "Properties");
                if (properties == null) control.Add(styles); else properties.AddBeforeSelf(styles);
            }
            var style = styles.Elements().FirstOrDefault(x => x.Name.LocalName == "Style" && string.Equals((string)x.Attribute("IsDefault"), "True", StringComparison.OrdinalIgnoreCase));
            if (style == null)
            {
                style = new XElement(ns + "Style", new XAttribute("IsDefault", "True"));
                styles.Add(style);
            }
            var font = style.Elements().FirstOrDefault(x => x.Name.LocalName == "Font");
            if (font == null) { font = new XElement(ns + "Font"); style.AddFirst(font); }
            var weight = font.Elements().FirstOrDefault(x => x.Name.LocalName == "Weight");
            if (weight == null) font.Add(new XElement(ns + "Weight", "Bold")); else weight.Value = "Bold";
        }

        private static bool IsBold(XElement control)
        {
            return control.Elements().Where(x => x.Name.LocalName == "Styles").SelectMany(x => x.Elements())
                .Where(x => x.Name.LocalName == "Style" && string.Equals((string)x.Attribute("IsDefault"), "True", StringComparison.OrdinalIgnoreCase))
                .SelectMany(x => x.Elements().Where(y => y.Name.LocalName == "Font"))
                .SelectMany(x => x.Elements().Where(y => y.Name.LocalName == "Weight"))
                .Any(x => string.Equals(x.Value, "Bold", StringComparison.OrdinalIgnoreCase));
        }

        private static bool IsFieldPairRow(XElement row, IDictionary<string, XElement> controls)
        {
            var ids = row.Descendants().Where(x => x.Name.LocalName == "Cell").SelectMany(x => x.Elements().Where(y => y.Name.LocalName == "Control")).Select(x => (string)x.Attribute("ID")).ToList();
            if (ids.Count != 2 || !controls.ContainsKey(ids[0]) || !controls.ContainsKey(ids[1])) return false;
            return string.Equals((string)controls[ids[0]].Attribute("Type"), "Label", StringComparison.OrdinalIgnoreCase) &&
                   !string.Equals((string)controls[ids[1]].Attribute("Type"), "Button", StringComparison.OrdinalIgnoreCase);
        }

        private static bool IsLongFieldRow(XElement row, IDictionary<string, XElement> controls)
        {
            var id = row.Descendants().Where(x => x.Name.LocalName == "Cell").SelectMany(x => x.Elements().Where(y => y.Name.LocalName == "Control")).Select(x => (string)x.Attribute("ID")).LastOrDefault();
            XElement control;
            if (id == null || !controls.TryGetValue(id, out control)) return false;
            var type = (string)control.Attribute("Type") ?? string.Empty;
            return type.IndexOf("Area", StringComparison.OrdinalIgnoreCase) >= 0 ||
                   string.Equals(type, "FilePostBack", StringComparison.OrdinalIgnoreCase);
        }

        private static XElement FindBodyGrid(XDocument document, string viewName)
        {
            var body = document.Descendants().FirstOrDefault(x => x.Name.LocalName == "Section" && string.Equals((string)x.Attribute("Type"), "Body", StringComparison.OrdinalIgnoreCase));
            var grid = body == null ? null : body.Elements().FirstOrDefault(x => x.Name.LocalName == "Control" && x.Attribute("LayoutType") != null);
            if (grid == null) throw new CliException("Generated capture View '" + viewName + "' has no body layout grid.");
            return grid;
        }

        private static XElement Control(XNamespace ns, string id, string type, string name, string propertyName, string propertyValue)
        {
            var properties = new XElement(ns + "Properties", Property(ns, "ControlName", name));
            if (propertyName != null) properties.Add(Property(ns, propertyName, propertyValue));
            return new XElement(ns + "Control", new XAttribute("ID", id), new XAttribute("Type", type), new XElement(ns + "Name", name), new XElement(ns + "DisplayName", name), properties);
        }

        private static XElement Property(XNamespace ns, string name, string value)
        {
            return new XElement(ns + "Property", new XElement(ns + "Name", name), new XElement(ns + "DisplayValue", value), new XElement(ns + "Value", value));
        }

        private static string NewId() { return Guid.NewGuid().ToString(); }

        private static void SetProperty(XElement properties, string name, string value)
        {
            foreach (var old in properties.Elements().Where(x => x.Name.LocalName == "Property" && string.Equals(ChildValue(x, "Name"), name, StringComparison.OrdinalIgnoreCase)).ToList()) old.Remove();
            var ns = properties.Name.Namespace;
            properties.Add(new XElement(ns + "Property", new XElement(ns + "Name", name), new XElement(ns + "DisplayValue", value), new XElement(ns + "Value", value)));
        }

        private static string PropertyValue(XElement control, string name)
        {
            var property = control.Elements().Where(x => x.Name.LocalName == "Properties").SelectMany(x => x.Elements())
                .FirstOrDefault(x => x.Name.LocalName == "Property" && string.Equals(ChildValue(x, "Name"), name, StringComparison.OrdinalIgnoreCase));
            return property == null ? null : ChildValue(property, "Value");
        }

        private static string ChildValue(XElement parent, string name)
        {
            var child = parent.Elements().FirstOrDefault(x => x.Name.LocalName == name);
            return child == null ? null : child.Value;
        }

        private sealed class LabelAboveFieldCell
        {
            public XElement Cell { get; set; }
            public string Property { get; set; }
            public int Section { get; set; }
            public bool Long { get; set; }
        }

        private sealed class EditableListLayout
        {
            public XElement Grid { get; set; }
            public XElement Header { get; set; }
            public XElement Display { get; set; }
            public XElement Footer { get; set; }
            public XElement Edit { get; set; }
            public IDictionary<string, XElement> ControlDefinitions { get; set; }
        }
    }
}

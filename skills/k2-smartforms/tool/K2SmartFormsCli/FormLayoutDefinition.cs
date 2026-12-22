using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;
using SourceCode.Forms.Authoring;
using SourceCode.Forms.Authoring.Eventing;
using Action = System.Action;
using RuleAction = SourceCode.Forms.Authoring.Eventing.Action;

namespace K2SmartFormsCli
{
    internal static class FormLayoutDefinition
    {
        public static void ConfigureGeneratedLayout(Form form, FormDefinition definition)
        {
            var panels = form.Panels.Cast<Panel>().ToList();
            var existing = panels.SelectMany(x => x.Areas.Cast<Area>()).ToList();
            var viewAreas = new Dictionary<string, Area>(StringComparer.OrdinalIgnoreCase);
            foreach (var viewName in definition.Views)
            {
                var area = existing.FirstOrDefault(x => x.Items.Cast<AreaItem>().Any(item =>
                    string.Equals(item.ViewName, viewName, StringComparison.OrdinalIgnoreCase)));
                if (area == null)
                    throw new CliException("Generated form '" + definition.Name + "' has no area for view '" + viewName + "'.");
                var viewItem = area.Items.Cast<AreaItem>().First(x =>
                    string.Equals(x.ViewName, viewName, StringComparison.OrdinalIgnoreCase));
                var control = form.Controls.Cast<Control>().SingleOrDefault(x => x.Guid == viewItem.Guid);
                if (control == null)
                    throw new CliException("Generated form '" + definition.Name + "' has no AreaItem control for view '" + viewName + "'.");

                SetControlProperty(control, "Title", definition.ResolveViewTitle(viewName));
                foreach (var pair in ViewInstanceSettings.Properties(definition, viewName)) SetControlProperty(control, pair.Key, pair.Value);
                viewAreas.Add(viewName, area);
            }

            if (definition.Tabs.Count == 0)
            {
                if (panels.Count != 1)
                    throw new CliException("Generated flat form '" + definition.Name + "' must contain one panel.");
                var ordered = definition.Views.Select(x => viewAreas[x]).ToList();
                if (!existing.SequenceEqual(ordered))
                {
                    foreach (var area in existing) panels[0].Areas.Remove(area);
                    foreach (var area in ordered) panels[0].Areas.Add(area);
                }
                return;
            }

            foreach (var panel in panels)
                foreach (var area in panel.Areas.Cast<Area>().ToList()) panel.Areas.Remove(area);
            form.Panels.Clear();
            foreach (var control in form.Controls.Cast<Control>().Where(x =>
                string.Equals(x.Type, "Panel", StringComparison.OrdinalIgnoreCase)).ToList())
                form.Controls.Remove(control);

            form.Layout = FormLayout.TabControl;
            foreach (var tab in definition.Tabs)
            {
                var panel = form.Panels.Add(tab.Name, tab.Name, PanelLayout.Rows);
                var control = new Control(tab.Name, "Panel") { Guid = panel.Guid, DisplayName = tab.Name };
                SetControlProperty(control, "ControlName", tab.Name);
                SetControlProperty(control, "Title", tab.Name);
                form.Controls.Add(control);
                foreach (var viewName in tab.Views) panel.Areas.Add(viewAreas[viewName]);
            }
            ConfigureGeneratedTabNavigation(form, definition);
        }

        private static void ConfigureGeneratedTabNavigation(Form form, FormDefinition definition)
        {
            if (definition.ListClickTabNavigation.Count == 0) return;

            var events = form.Events.Cast<Event>()
                .Concat(form.States.Cast<State>().SelectMany(StateEvents)).ToList();
            foreach (var navigation in definition.ListClickTabNavigation)
            {
                var item = form.Panels.Cast<Panel>().SelectMany(x => x.Areas.Cast<Area>())
                    .SelectMany(x => x.Items.Cast<AreaItem>()).First(x =>
                        string.Equals(x.ViewName, navigation.SourceView, StringComparison.OrdinalIgnoreCase));
                var panel = form.Panels.Cast<Panel>().Single(x =>
                    string.Equals(x.Name, navigation.TargetTab, StringComparison.OrdinalIgnoreCase));
                var rule = events.FirstOrDefault(x => x.EventType == EventType.User &&
                    x.SourceType == EventSourceType.View && !x.IsReference && x.InstanceGuid == item.Guid &&
                    string.Equals(x.SourceName, navigation.SourceView, StringComparison.OrdinalIgnoreCase) &&
                    string.Equals(x.Name, "ListClick", StringComparison.OrdinalIgnoreCase));
                if (rule == null || rule.Handlers.Count == 0)
                    throw new CliException("Generated form '" + definition.Name + "' has no list-click rule for '" + navigation.SourceView + "'.");

                var actions = rule.Handlers[0].Actions;
                var panelId = panel.Guid.ToString();
                foreach (var action in actions.Cast<RuleAction>().Where(x =>
                    x.ActionType == ActionType.Focus &&
                    x.Properties.Cast<Property>().Any(p => p.Name == "Location" && p.Value == "Form") &&
                    x.Properties.Cast<Property>().Any(p => p.Name == "PanelID" && p.Value == panelId)).ToList())
                    actions.Remove(action);

                var focus = new RuleAction
                {
                    DefinitionGuid = Guid.NewGuid(),
                    ActionType = ActionType.Focus,
                    ExecutionType = ActionExecutionType.Synchronous
                };
                focus.Properties.Add(new Property("Location", "Form"));
                focus.Properties.Add(new Property("PanelID", panelId, panel.Name, panel.Name));
                actions.Add(focus);
            }
        }

        private static IEnumerable<Event> StateEvents(State state)
        {
            return state.Events.Cast<Event>().Concat(state.States.Cast<State>().SelectMany(StateEvents));
        }

        private static void SetControlProperty(Control control, string name, string value)
        {
            var property = control.Properties.Cast<Property>().FirstOrDefault(x =>
                string.Equals(x.Name, name, StringComparison.OrdinalIgnoreCase));
            if (property == null)
                control.Properties.Add(new Property(name, value, value, value));
            else
            {
                property.NameValue = value;
                property.DisplayValue = value;
                property.Value = value;
            }
        }

        public static string RemoveFrameworkViews(string xml, IEnumerable<Guid> viewGuids, out bool changed)
        {
            var targets = new HashSet<string>((viewGuids ?? Enumerable.Empty<Guid>())
                .Where(x => x != Guid.Empty).Select(x => x.ToString()), StringComparer.OrdinalIgnoreCase);
            if (targets.Count == 0)
            {
                changed = false;
                return xml;
            }

            var document = Parse(xml);
            var form = FindForm(document);
            var items = form.Descendants().Where(x => x.Name.LocalName == "Item" &&
                x.Attribute("ViewID") != null && targets.Contains((string)x.Attribute("ViewID"))).ToList();
            changed = items.Count > 0;
            if (!changed) return xml;

            var instanceIds = new HashSet<string>(items.Select(x => (string)x.Attribute("ID"))
                .Where(x => !string.IsNullOrWhiteSpace(x)), StringComparer.OrdinalIgnoreCase);
            var structuralIds = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var item in items)
            {
                var area = item.Ancestors().FirstOrDefault(x => x.Name.LocalName == "Area");
                if (area == null)
                    throw new CliException("Refusing to remove a redundant framework View whose Form layout item has no containing Area.");
                var retainedView = area.Descendants().FirstOrDefault(x => x.Name.LocalName == "Item" &&
                    x.Attribute("ViewID") != null && !targets.Contains((string)x.Attribute("ViewID")));
                if (retainedView != null)
                    throw new CliException("Refusing to remove redundant framework View '" +
                        ((string)item.Attribute("ViewName") ?? (string)item.Attribute("ViewID")) +
                        "' because its layout Area also contains business View '" +
                        ((string)retainedView.Attribute("ViewName") ?? (string)retainedView.Attribute("ViewID")) + "'.");
                foreach (var node in area.DescendantsAndSelf().Where(x =>
                    (x.Name.LocalName == "Area" || x.Name.LocalName == "Item") && x.Attribute("ID") != null))
                    structuralIds.Add((string)node.Attribute("ID"));
                area.Remove();
            }

            var controls = RequiredChild(form, "Controls");
            foreach (var control in controls.Elements().Where(x => x.Name.LocalName == "Control" &&
                structuralIds.Contains((string)x.Attribute("ID"))).ToList())
                control.Remove();

            foreach (var action in form.Descendants().Where(x => x.Name.LocalName == "Action" &&
                ReferencesAnyInstance(x, instanceIds)).ToList())
                action.Remove();
            foreach (var rule in form.Descendants().Where(x => x.Name.LocalName == "Event" &&
                ReferencesFrameworkSource(x, instanceIds)).ToList())
                rule.Remove();

            return document.ToString(SaveOptions.DisableFormatting);
        }

        public static void VerifyFrameworkViewsAbsent(string xml, IEnumerable<Guid> viewGuids, string formName)
        {
            var targets = new HashSet<string>((viewGuids ?? Enumerable.Empty<Guid>())
                .Where(x => x != Guid.Empty).Select(x => x.ToString()), StringComparer.OrdinalIgnoreCase);
            if (targets.Count == 0) return;
            var form = FindForm(Parse(xml));
            var remaining = form.Descendants().Where(x => x.Name.LocalName == "Item" &&
                x.Attribute("ViewID") != null && targets.Contains((string)x.Attribute("ViewID")))
                .Select(x => (string)x.Attribute("ViewName") ?? ChildValue(x, "Name") ?? (string)x.Attribute("ViewID"))
                .ToList();
            if (remaining.Count > 0)
                throw new CliException("K2 Form '" + formName + "' retains redundant framework View(s): " +
                    string.Join(", ", remaining.ToArray()) + ".");
        }

        public static string Apply(string xml, FormDefinition definition, ResolvedCommonHeader header, IDictionary<string, string> headerParameters, IDictionary<Guid, ResolvedHeaderControlTransfer> headerControlTransfers)
        {
            var document = Parse(xml);
            var form = FindForm(document);
            ApplyViewTitles(form, definition);
            XElement headerArea = null;
            XElement footerArea = null;
            if (header != null)
            {
                headerArea = FindHeaderArea(form, header, definition.Name);
                if (header.Footer != null) footerArea = FindFooterArea(form, header.Footer, definition.Name);
                ApplyHeader(form, header, headerParameters, headerControlTransfers);
                if (header.Footer != null) ApplyFooter(form, header.Footer);
            }
            if (definition.Tabs.Count == 0)
            {
                ReorderFlatAreas(form, definition, headerArea, footerArea);
                return document.ToString(SaveOptions.DisableFormatting);
            }
            form.SetAttributeValue("Layout", "TabControl");
            var controls = RequiredChild(form, "Controls");
            var panels = RequiredChild(form, "Panels");
            var originalPanels = panels.Elements().Where(x => x.Name.LocalName == "Panel").ToList();

            var viewAreas = new Dictionary<string, XElement>(StringComparer.OrdinalIgnoreCase);
            foreach (var viewName in definition.Views)
            {
                var item = originalPanels.SelectMany(x => x.Descendants())
                    .FirstOrDefault(x => x.Name.LocalName == "Item" && string.Equals((string)x.Attribute("ViewName"), viewName, StringComparison.OrdinalIgnoreCase));
                if (item == null) throw new CliException("Generated form '" + definition.Name + "' has no layout item for view '" + viewName + "'.");
                var area = item.Ancestors().FirstOrDefault(x => x.Name.LocalName == "Area");
                if (area == null) throw new CliException("Generated form '" + definition.Name + "' view '" + viewName + "' has no containing area.");
                viewAreas[viewName] = new XElement(area);
            }

            foreach (var oldPanelControl in controls.Elements().Where(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("Type"), "Panel", StringComparison.OrdinalIgnoreCase)).ToList())
                oldPanelControl.Remove();
            panels.RemoveNodes();

            foreach (var tab in definition.Tabs)
            {
                var panelId = NewId();
                controls.Add(BuildPanelControl(controls.Name.Namespace, panelId, tab.Name));
                var panel = new XElement(panels.Name.Namespace + "Panel",
                    new XAttribute("ID", panelId),
                    new XAttribute("DisplayName", tab.Name),
                    new XAttribute("Layout", "Rows"),
                    new XElement(panels.Name.Namespace + "Name", tab.Name),
                    new XElement(panels.Name.Namespace + "DisplayName", tab.Name));
                var areas = new XElement(panels.Name.Namespace + "Areas");
                panel.Add(areas);
                if (headerArea != null && object.ReferenceEquals(tab, definition.Tabs[0])) areas.Add(new XElement(headerArea));
                foreach (var viewName in tab.Views) areas.Add(new XElement(viewAreas[viewName]));
                if (tab.Worklist != null) areas.Add(BuildWorklistArea(form, controls, tab, definition.Name));
                if (definition.WorkflowStartButton != null && string.Equals(definition.WorkflowStartButton.Tab, tab.Name, StringComparison.OrdinalIgnoreCase))
                    areas.Add(BuildWorkflowStartArea(form, controls, definition));
                if (footerArea != null && object.ReferenceEquals(tab, definition.Tabs[definition.Tabs.Count - 1])) areas.Add(new XElement(footerArea));
                panels.Add(panel);
            }
            ApplyListClickTabNavigation(form, definition);
            return document.ToString(SaveOptions.DisableFormatting);
        }

        public static void Verify(string xml, FormDefinition definition, ResolvedCommonHeader header, IDictionary<string, string> headerParameters, IDictionary<Guid, ResolvedHeaderControlTransfer> headerControlTransfers)
        {
            var document = Parse(xml);
            var form = FindForm(document);
            VerifyViewTitles(form, definition);
            if (header != null) VerifyHeader(form, header, headerParameters, headerControlTransfers, definition.Name);
            if (definition.Tabs.Count == 0)
            {
                VerifyFlatAreaOrder(form, definition, header);
                VerifyFrameworkPositions(form, header, definition.Name);
                return;
            }
            if (!string.Equals((string)form.Attribute("Layout"), "TabControl", StringComparison.OrdinalIgnoreCase))
                throw new CliException("K2 Form '" + definition.Name + "' has multiple tabs but Layout is '" + (string)form.Attribute("Layout") + "', expected 'TabControl'.");
            var controls = RequiredChild(form, "Controls");
            var panels = RequiredChild(form, "Panels").Elements().Where(x => x.Name.LocalName == "Panel").ToList();
            if (panels.Count != definition.Tabs.Count)
                throw new CliException("K2 Form '" + definition.Name + "' has " + panels.Count + " tabs, expected " + definition.Tabs.Count + ".");

            for (var index = 0; index < definition.Tabs.Count; index++)
            {
                var expected = definition.Tabs[index];
                var panel = panels[index];
                if (!string.Equals(ChildValue(panel, "Name"), expected.Name, StringComparison.Ordinal))
                    throw new CliException("K2 Form '" + definition.Name + "' tab " + (index + 1) + " is '" + ChildValue(panel, "Name") + "', expected '" + expected.Name + "'.");
                var actualViews = panel.Descendants().Where(x => x.Name.LocalName == "Item" && x.Attribute("ViewID") != null)
                    .Where(x => header == null || !string.Equals((string)x.Attribute("ViewID"), header.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase))
                    .Where(x => header == null || header.Footer == null || !string.Equals((string)x.Attribute("ViewID"), header.Footer.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase))
                    .Select(x => (string)x.Attribute("ViewName") ?? ChildValue(x, "Name")).ToList();
                if (!actualViews.SequenceEqual(expected.Views, StringComparer.OrdinalIgnoreCase))
                    throw new CliException("K2 Form '" + definition.Name + "' tab '" + expected.Name + "' has the wrong view layout.");
                var headerCount = panel.Descendants().Count(x => x.Name.LocalName == "Item" && header != null && string.Equals((string)x.Attribute("ViewID"), header.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase));
                if (header != null && headerCount != (index == 0 ? 1 : 0))
                    throw new CliException("K2 Form '" + definition.Name + "' common header must occur once on the first tab only.");
                var footerCount = panel.Descendants().Count(x => x.Name.LocalName == "Item" && header != null && header.Footer != null && string.Equals((string)x.Attribute("ViewID"), header.Footer.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase));
                if (header != null && header.Footer != null && footerCount != (index == definition.Tabs.Count - 1 ? 1 : 0))
                    throw new CliException("K2 Form '" + definition.Name + "' common footer must occur once on the last tab only.");
                if (expected.Worklist != null) VerifyWorklist(form, controls, panel, definition, expected);
                if (definition.WorkflowStartButton != null && string.Equals(definition.WorkflowStartButton.Tab, expected.Name, StringComparison.OrdinalIgnoreCase))
                    VerifyWorkflowStartButton(form, controls, panel, definition);
            }
            VerifyListClickTabNavigation(form, definition);
            VerifyFrameworkPositions(form, header, definition.Name);
        }

        private static void ApplyListClickTabNavigation(XElement form, FormDefinition definition)
        {
            foreach (var navigation in definition.ListClickTabNavigation)
            {
                var sourceItem = form.Descendants().First(x => x.Name.LocalName == "Item" &&
                    string.Equals((string)x.Attribute("ViewName"), navigation.SourceView, StringComparison.OrdinalIgnoreCase));
                var sourceInstanceId = (string)sourceItem.Attribute("ID");
                var targetPanel = RequiredChild(form, "Panels").Elements().First(x => x.Name.LocalName == "Panel" &&
                    string.Equals(ChildValue(x, "Name"), navigation.TargetTab, StringComparison.OrdinalIgnoreCase));
                var targetPanelId = (string)targetPanel.Attribute("ID");
                var listClick = FindListClickEvent(form, navigation.SourceView, sourceInstanceId);
                if (listClick == null)
                    throw new CliException("Generated form '" + definition.Name + "' has no list-click rule for '" + navigation.SourceView + "'.");
                var handler = RequiredChild(RequiredChild(listClick, "Handlers"), "Handler");
                var actions = RequiredChild(handler, "Actions");
                foreach (var existing in actions.Elements().Where(x => IsTabFocusAction(x, targetPanelId)).ToList()) existing.Remove();
                actions.Add(BuildTabFocusAction(form.Name.Namespace, targetPanelId, navigation.TargetTab));
            }
        }

        private static void VerifyListClickTabNavigation(XElement form, FormDefinition definition)
        {
            foreach (var navigation in definition.ListClickTabNavigation)
            {
                var sourceItem = form.Descendants().First(x => x.Name.LocalName == "Item" &&
                    string.Equals((string)x.Attribute("ViewName"), navigation.SourceView, StringComparison.OrdinalIgnoreCase));
                var sourceInstanceId = (string)sourceItem.Attribute("ID");
                var targetPanel = RequiredChild(form, "Panels").Elements().First(x => x.Name.LocalName == "Panel" &&
                    string.Equals(ChildValue(x, "Name"), navigation.TargetTab, StringComparison.OrdinalIgnoreCase));
                var targetPanelId = (string)targetPanel.Attribute("ID");
                var listClick = FindListClickEvent(form, navigation.SourceView, sourceInstanceId);
                if (listClick == null)
                    throw new CliException("K2 Form '" + definition.Name + "' has no list-click rule for '" + navigation.SourceView + "'.");
                var actions = listClick.Descendants().Where(x => x.Name.LocalName == "Action").ToList();
                var focusActions = actions.Where(x => IsTabFocusAction(x, targetPanelId)).ToList();
                if (focusActions.Count != 1)
                    throw new CliException("K2 Form '" + definition.Name + "' must have exactly one list-click action that changes to tab '" + navigation.TargetTab + "'.");
                var readIndexes = actions.Select((action, index) => new { action, index })
                    .Where(x => string.Equals((string)x.action.Attribute("Type"), "Execute", StringComparison.OrdinalIgnoreCase) &&
                        string.Equals(ReadActionProperty(x.action, "Method"), "Read", StringComparison.OrdinalIgnoreCase))
                    .Select(x => x.index).ToList();
                if (readIndexes.Count == 0 || actions.IndexOf(focusActions[0]) <= readIndexes.Max())
                    throw new CliException("K2 Form '" + definition.Name + "' must load the selected '" + navigation.SourceView + "' item before changing to tab '" + navigation.TargetTab + "'.");
            }
        }

        private static XElement FindListClickEvent(XElement form, string sourceView, string sourceInstanceId)
        {
            return form.Descendants().FirstOrDefault(x => x.Name.LocalName == "Event" &&
                string.Equals((string)x.Attribute("Type"), "User", StringComparison.OrdinalIgnoreCase) &&
                string.Equals((string)x.Attribute("SourceType"), "View", StringComparison.OrdinalIgnoreCase) &&
                string.Equals((string)x.Attribute("SourceName"), sourceView, StringComparison.OrdinalIgnoreCase) &&
                string.Equals((string)x.Attribute("InstanceID"), sourceInstanceId, StringComparison.OrdinalIgnoreCase) &&
                !string.Equals((string)x.Attribute("IsReference"), "True", StringComparison.OrdinalIgnoreCase) &&
                string.Equals(ChildValue(x, "Name"), "ListClick", StringComparison.OrdinalIgnoreCase));
        }

        internal static XElement BuildTabFocusAction(XNamespace ns, string panelId, string tabName)
        {
            return new XElement(ns + "Action", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                new XAttribute("Type", "Focus"), new XAttribute("ExecutionType", "Synchronous"),
                new XElement(ns + "Properties",
                    Property(ns, "Location", "Form", false),
                    new XElement(ns + "Property", new XElement(ns + "Name", "PanelID"),
                        new XElement(ns + "DisplayValue", tabName), new XElement(ns + "NameValue", tabName),
                        new XElement(ns + "Value", panelId))));
        }

        private static bool IsTabFocusAction(XElement action, string panelId)
        {
            return string.Equals((string)action.Attribute("Type"), "Focus", StringComparison.OrdinalIgnoreCase) &&
                string.Equals(ReadActionProperty(action, "Location"), "Form", StringComparison.OrdinalIgnoreCase) &&
                string.Equals(ReadActionProperty(action, "PanelID"), panelId, StringComparison.OrdinalIgnoreCase);
        }

        private static XElement FindHeaderArea(XElement form, ResolvedCommonHeader header, string formName)
        {
            var item = form.Descendants().FirstOrDefault(x => x.Name.LocalName == "Item" &&
                string.Equals((string)x.Attribute("ViewID"), header.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase));
            if (item == null) throw new CliException("Generated form '" + formName + "' has no layout item for common header '" + header.ViewName + "'.");
            var area = item.Ancestors().FirstOrDefault(x => x.Name.LocalName == "Area");
            if (area == null) throw new CliException("Generated form '" + formName + "' common header has no containing area.");
            return area;
        }

        private static XElement FindFooterArea(XElement form, ResolvedCommonFooter footer, string formName)
        {
            var item = form.Descendants().FirstOrDefault(x => x.Name.LocalName == "Item" &&
                string.Equals((string)x.Attribute("ViewID"), footer.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase));
            if (item == null) throw new CliException("Generated form '" + formName + "' has no layout item for common footer '" + footer.ViewName + "'.");
            var area = item.Ancestors().FirstOrDefault(x => x.Name.LocalName == "Area");
            if (area == null) throw new CliException("Generated form '" + formName + "' common footer has no containing area.");
            return area;
        }

        private static void ReorderFrameworkAreas(XElement form, XElement headerArea, XElement footerArea, string formName)
        {
            if (headerArea == null) return;
            var panels = RequiredChild(form, "Panels").Elements().Where(x => x.Name.LocalName == "Panel").ToList();
            if (panels.Count == 0) throw new CliException("Generated form '" + formName + "' has no layout panels.");
            var firstAreas = panels[0].Elements().FirstOrDefault(x => x.Name.LocalName == "Areas");
            var lastAreas = panels[panels.Count - 1].Elements().FirstOrDefault(x => x.Name.LocalName == "Areas");
            if (firstAreas == null || lastAreas == null) throw new CliException("Generated form '" + formName + "' has a panel without Areas.");
            headerArea.Remove();
            firstAreas.AddFirst(headerArea);
            if (footerArea == null) return;
            footerArea.Remove();
            lastAreas.Add(footerArea);
        }

        private static void ReorderFlatAreas(XElement form, FormDefinition definition, XElement headerArea, XElement footerArea)
        {
            var panels = RequiredChild(form, "Panels").Elements().Where(x => x.Name.LocalName == "Panel").ToList();
            if (panels.Count != 1) throw new CliException("Generated flat form '" + definition.Name + "' has " + panels.Count + " panels, expected one.");
            var areas = panels[0].Elements().FirstOrDefault(x => x.Name.LocalName == "Areas");
            if (areas == null) throw new CliException("Generated flat form '" + definition.Name + "' has no Areas collection.");
            var ordered = new List<XElement>();
            if (headerArea != null) ordered.Add(headerArea);
            foreach (var viewName in definition.Views)
            {
                var item = form.Descendants().FirstOrDefault(x => x.Name.LocalName == "Item" && string.Equals((string)x.Attribute("ViewName"), viewName, StringComparison.OrdinalIgnoreCase));
                var area = item == null ? null : item.Ancestors().FirstOrDefault(x => x.Name.LocalName == "Area");
                if (area == null) throw new CliException("Generated flat form '" + definition.Name + "' has no area for view '" + viewName + "'.");
                ordered.Add(area);
            }
            if (footerArea != null) ordered.Add(footerArea);
            foreach (var area in ordered) area.Remove();
            areas.RemoveNodes();
            foreach (var area in ordered) areas.Add(area);
        }

        private static void VerifyFlatAreaOrder(XElement form, FormDefinition definition, ResolvedCommonHeader header)
        {
            var panels = RequiredChild(form, "Panels").Elements().Where(x => x.Name.LocalName == "Panel").ToList();
            if (panels.Count != 1) throw new CliException("K2 flat Form '" + definition.Name + "' has " + panels.Count + " panels, expected one.");
            var actual = panels[0].Descendants().Where(x => x.Name.LocalName == "Item" && x.Attribute("ViewID") != null)
                .Where(x => header == null || !string.Equals((string)x.Attribute("ViewID"), header.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase))
                .Where(x => header == null || header.Footer == null || !string.Equals((string)x.Attribute("ViewID"), header.Footer.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase))
                .Select(x => (string)x.Attribute("ViewName") ?? ChildValue(x, "Name")).ToList();
            if (!actual.SequenceEqual(definition.Views, StringComparer.OrdinalIgnoreCase))
                throw new CliException("K2 flat Form '" + definition.Name + "' has the wrong view layout order.");
        }

        private static void ApplyHeader(XElement form, ResolvedCommonHeader header, IDictionary<string, string> parameters, IDictionary<Guid, ResolvedHeaderControlTransfer> controlTransfers)
        {
            var item = form.Descendants().First(x => x.Name.LocalName == "Item" && string.Equals((string)x.Attribute("ViewID"), header.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase));
            var instanceId = (string)item.Attribute("ID");
            var controls = RequiredChild(form, "Controls");
            var control = controls.Elements().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("ID"), instanceId, StringComparison.OrdinalIgnoreCase));
            if (control == null) throw new CliException("Generated form has no AreaItem control for common header '" + header.ViewName + "'.");
            if (!string.IsNullOrWhiteSpace(header.InstanceName))
            {
                SetChildValue(item, "Name", header.InstanceName);
                SetChildValue(control, "Name", header.InstanceName);
                SetChildValue(control, "DisplayName", header.InstanceName);
                SetProperty(control, "ControlName", header.InstanceName);
            }
            SetProperty(control, "Title", header.Title ?? string.Empty);
            if (header.IsCollapsible.HasValue) SetProperty(control, "IsCollapsible", Bool(header.IsCollapsible.Value));
            if (!string.IsNullOrWhiteSpace(header.InitializeEvent))
            {
                if (header.InitializeEventDefinitionId == Guid.Empty)
                    throw new CliException("Common header '" + header.ViewName + "' initialize rule has no definition ID.");
                var initActions = EnsureFormLifecycleActions(form, "Init", "Init", "Initializing", "When the Form is Initializing");
                foreach (var generatedMethodCall in initActions.Elements().Where(x =>
                    string.Equals((string)x.Attribute("Type"), "Execute", StringComparison.OrdinalIgnoreCase) &&
                    string.Equals((string)x.Attribute("InstanceID"), instanceId, StringComparison.OrdinalIgnoreCase) &&
                    string.Equals(ReadActionProperty(x, "Method"), header.InitializeEvent, StringComparison.OrdinalIgnoreCase) &&
                    string.IsNullOrWhiteSpace(ReadActionProperty(x, "EventID"))).ToList()) generatedMethodCall.Remove();
                RemoveRuleCall(initActions, instanceId, header.InitializeEventDefinitionId);
                initActions.AddFirst(BuildRuleCall(form.Name.Namespace, instanceId, header.InitializeEventDefinitionId,
                    "When " + header.DisplayName + " executed Initialize", null, parameters));
            }
            else if (parameters != null && parameters.Count > 0)
                throw new CliException("Common header '" + header.ViewName + "' has parameter bindings but no initialize rule was configured.");

            XElement serverActions = null;
            if ((controlTransfers != null && controlTransfers.Count > 0) || (header.ServerRules != null && header.ServerRules.Count > 0))
                serverActions = EnsureFormLifecycleActions(form, "ServerPreRender", "FormServerPreRenderEvent", "When the server loads the Form", "When the server loads the Form");
            var transfers = controlTransfers == null ? new List<ResolvedHeaderControlTransfer>() : controlTransfers.Values.ToList();
            foreach (var transfer in transfers)
            {
                foreach (var existing in serverActions.Elements().Where(x => IsControlTransfer(x, instanceId, transfer.ControlGuid)).ToList()) existing.Remove();
            }
            foreach (var serverRule in header.ServerRules ?? new List<ResolvedHeaderRule>())
                RemoveRuleCall(serverActions, instanceId, serverRule.DefinitionId);
            Action addRules = delegate
            {
                foreach (var serverRule in header.ServerRules ?? new List<ResolvedHeaderRule>())
                    serverActions.Add(BuildRuleCall(form.Name.Namespace, instanceId, serverRule.DefinitionId,
                        "When the server loads " + header.DisplayName + " View", "ServerRuleExecute", null));
            };
            Action addTransfer = delegate { if (transfers.Count > 0) serverActions.Add(BuildControlTransfer(form, instanceId, transfers)); };
            if (header.ServerRulesBeforeControlTransfers) { addRules(); addTransfer(); }
            else { addTransfer(); addRules(); }
        }

        private static void ApplyFooter(XElement form, ResolvedCommonFooter footer)
        {
            var item = form.Descendants().First(x => x.Name.LocalName == "Item" && string.Equals((string)x.Attribute("ViewID"), footer.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase));
            var instanceId = (string)item.Attribute("ID");
            var control = RequiredChild(form, "Controls").Elements().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("ID"), instanceId, StringComparison.OrdinalIgnoreCase));
            if (control == null) throw new CliException("Generated form has no AreaItem control for common footer '" + footer.ViewName + "'.");
            SetProperty(control, "Title", footer.Title ?? string.Empty);
        }

        private static void VerifyHeader(XElement form, ResolvedCommonHeader header, IDictionary<string, string> parameters, IDictionary<Guid, ResolvedHeaderControlTransfer> controlTransfers, string formName)
        {
            var item = form.Descendants().FirstOrDefault(x => x.Name.LocalName == "Item" && string.Equals((string)x.Attribute("ViewID"), header.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase));
            if (item == null) throw new CliException("K2 Form '" + formName + "' is missing common header '" + header.ViewName + "'.");
            var instanceId = (string)item.Attribute("ID");
            var controls = RequiredChild(form, "Controls");
            var control = controls.Elements().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("ID"), instanceId, StringComparison.OrdinalIgnoreCase));
            var title = control == null ? null : ReadProperty(control, "Title") ?? string.Empty;
            if (!string.Equals(title, header.Title ?? string.Empty, StringComparison.Ordinal))
                throw new CliException("K2 Form '" + formName + "' common header title does not match the environment configuration.");
            if (!string.IsNullOrWhiteSpace(header.InstanceName))
            {
                if (!string.Equals(ChildValue(item, "Name"), header.InstanceName, StringComparison.Ordinal) || control == null ||
                    !string.Equals(ChildValue(control, "Name"), header.InstanceName, StringComparison.Ordinal) ||
                    !string.Equals(ChildValue(control, "DisplayName"), header.InstanceName, StringComparison.Ordinal) ||
                    !string.Equals(ReadProperty(control, "ControlName"), header.InstanceName, StringComparison.Ordinal))
                    throw new CliException("K2 Form '" + formName + "' common header instance name must be '" + header.InstanceName + "'.");
            }
            if (header.IsCollapsible.HasValue && (control == null || !string.Equals(ReadProperty(control, "IsCollapsible"), Bool(header.IsCollapsible.Value), StringComparison.OrdinalIgnoreCase)))
                throw new CliException("K2 Form '" + formName + "' common header collapsible setting does not match the environment configuration.");
            VerifyFrameworkPositions(form, header, formName);
            if (!string.IsNullOrWhiteSpace(header.InitializeEvent))
            {
                var initEvent = FindFormLifecycleEvent(form, "Init");
                var action = initEvent == null ? null : FindRuleCall(initEvent, instanceId, header.InitializeEventDefinitionId);
                if (action == null) throw new CliException("K2 Form '" + formName + "' does not call common header initialize rule '" + header.InitializeEvent + "' from 'When the Form is Initializing'.");
                foreach (var binding in parameters ?? new Dictionary<string, string>())
                {
                    var parameter = action.Descendants().FirstOrDefault(x => x.Name.LocalName == "Parameter" && string.Equals((string)x.Attribute("TargetID"), binding.Key, StringComparison.OrdinalIgnoreCase));
                    var actual = parameter == null ? null : parameter.Elements().FirstOrDefault(x => x.Name.LocalName == "SourceValue");
                    if (actual == null || !string.Equals(actual.Value, binding.Value ?? string.Empty, StringComparison.Ordinal))
                        throw new CliException("K2 Form '" + formName + "' common header parameter '" + binding.Key + "' is not configured as expected.");
                }
            }
            var serverEventForTransfers = FindFormLifecycleEvent(form, "ServerPreRender");
            var configuredTransfers = controlTransfers == null ? new List<ResolvedHeaderControlTransfer>() : controlTransfers.Values.ToList();
            var transferActions = serverEventForTransfers == null ? new List<XElement>() : serverEventForTransfers.Descendants()
                .Where(x => x.Name.LocalName == "Action" && configuredTransfers.Any(t => IsControlTransfer(x, instanceId, t.ControlGuid))).Distinct().ToList();
            if (configuredTransfers.Count > 0 && transferActions.Count != 1)
                throw new CliException("K2 Form '" + formName + "' must use one combined server-load transfer action for all configured common-header controls.");
            foreach (var transfer in configuredTransfers)
            {
                var action = transferActions.FirstOrDefault(x => IsControlTransfer(x, instanceId, transfer.ControlGuid));
                if (action == null) throw new CliException("K2 Form '" + formName + "' does not transfer '" + transfer.ControlName + "' from 'When the server loads the Form'.");
                var parameter = action.Descendants().First(x => x.Name.LocalName == "Parameter" && string.Equals((string)x.Attribute("TargetID"), transfer.ControlGuid.ToString(), StringComparison.OrdinalIgnoreCase));
                var source = parameter.Elements().FirstOrDefault(x => x.Name.LocalName == "SourceValue");
                if (source == null || !string.Equals(source.Value, transfer.ValueTemplate ?? string.Empty, StringComparison.Ordinal))
                    throw new CliException("K2 Form '" + formName + "' common header control '" + transfer.ControlName + "' does not receive the configured value.");
            }
            foreach (var serverRule in header.ServerRules ?? new List<ResolvedHeaderRule>())
            {
                var inherited = form.Descendants().Any(x => x.Name.LocalName == "Event" &&
                    string.Equals((string)x.Attribute("SourceType"), "View", StringComparison.OrdinalIgnoreCase) &&
                    string.Equals((string)x.Attribute("InstanceID"), instanceId, StringComparison.OrdinalIgnoreCase) &&
                    string.Equals((string)x.Attribute("DefinitionID"), serverRule.DefinitionId.ToString(), StringComparison.OrdinalIgnoreCase));
                if (!inherited) throw new CliException("K2 Form '" + formName + "' does not contain inherited common header server rule '" + serverRule.Name + "'.");
                var serverEvent = FindFormLifecycleEvent(form, "ServerPreRender");
                var action = serverEvent == null ? null : FindRuleCall(serverEvent, instanceId, serverRule.DefinitionId);
                if (action == null) throw new CliException("K2 Form '" + formName + "' does not call common header server rule '" + serverRule.Name + "' from 'When the server loads the Form'.");
                if (!string.Equals(ReadActionProperty(action, "DesignTemplate"), "ServerRuleExecute", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("K2 Form '" + formName + "' common header server rule call is missing DesignTemplate=ServerRuleExecute.");
                if (configuredTransfers.Count > 0)
                {
                    var actionList = serverEvent.Descendants().Where(x => x.Name.LocalName == "Action").ToList();
                    var ruleIndex = actionList.IndexOf(action);
                    var transferIndex = actionList.IndexOf(transferActions[0]);
                    var correctOrder = header.ServerRulesBeforeControlTransfers ? ruleIndex < transferIndex : transferIndex < ruleIndex;
                    if (!correctOrder) throw new CliException("K2 Form '" + formName + "' common-header server-load rule/transfer order does not match the environment configuration.");
                }
            }
        }

        private static void VerifyFrameworkPositions(XElement form, ResolvedCommonHeader header, string formName)
        {
            if (header == null) return;
            var items = form.Descendants().Where(x => x.Name.LocalName == "Item" && x.Attribute("ViewID") != null).ToList();
            var headerIndex = items.FindIndex(x => string.Equals((string)x.Attribute("ViewID"), header.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase));
            if (headerIndex != 0) throw new CliException("K2 Form '" + formName + "' common header must be the first view position.");
            if (header.Footer == null) return;
            var footerIndex = items.FindIndex(x => string.Equals((string)x.Attribute("ViewID"), header.Footer.ViewGuid.ToString(), StringComparison.OrdinalIgnoreCase));
            if (footerIndex != items.Count - 1) throw new CliException("K2 Form '" + formName + "' common footer must be the last view position.");
            var footerItem = items[footerIndex];
            var footerControl = RequiredChild(form, "Controls").Elements().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("ID"), (string)footerItem.Attribute("ID"), StringComparison.OrdinalIgnoreCase));
            if (footerControl == null || !string.Equals(ReadProperty(footerControl, "Title") ?? string.Empty, header.Footer.Title ?? string.Empty, StringComparison.Ordinal))
                throw new CliException("K2 Form '" + formName + "' common footer title does not match the environment configuration.");
        }

        private static XElement BuildControlTransfer(XElement form, string instanceId, IEnumerable<ResolvedHeaderControlTransfer> transfers)
        {
            var ns = form.Name.Namespace;
            var formName = ChildValue(form, "Name") ?? (string)form.Attribute("Name") ?? string.Empty;
            var properties = new XElement(ns + "Properties",
                Property(ns, "Location", "Form", false),
                Property(ns, "DesignTemplate", "ServerDataTransfer", false),
                new XElement(ns + "Property", new XElement(ns + "Name", "FormID"), new XElement(ns + "DisplayValue", formName), new XElement(ns + "NameValue", formName), new XElement(ns + "Value", (string)form.Attribute("ID"))));
            var parameters = new XElement(ns + "Parameters");
            foreach (var transfer in transfers)
                parameters.Add(new XElement(ns + "Parameter", new XAttribute("SourceID", "Sources"), new XAttribute("SourceType", "Value"),
                        new XAttribute("TargetInstanceID", instanceId), new XAttribute("TargetID", transfer.ControlGuid.ToString()),
                        new XAttribute("TargetName", transfer.ControlName), new XAttribute("TargetDisplayName", transfer.ControlName),
                        new XAttribute("TargetType", "Control"),
                        new XElement(ns + "SourceValue", new XAttribute(XNamespace.Xml + "space", "preserve"), transfer.ValueTemplate ?? string.Empty)));
            return new XElement(ns + "Action", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                new XAttribute("Type", "Transfer"), new XAttribute("ExecutionType", "Synchronous"), properties, parameters);
        }

        private static bool IsControlTransfer(XElement action, string instanceId, Guid controlGuid)
        {
            return string.Equals((string)action.Attribute("Type"), "Transfer", StringComparison.OrdinalIgnoreCase) &&
                string.Equals(ReadActionProperty(action, "DesignTemplate"), "ServerDataTransfer", StringComparison.OrdinalIgnoreCase) &&
                action.Descendants().Any(x => x.Name.LocalName == "Parameter" &&
                    string.Equals((string)x.Attribute("TargetInstanceID"), instanceId, StringComparison.OrdinalIgnoreCase) &&
                    string.Equals((string)x.Attribute("TargetID"), controlGuid.ToString(), StringComparison.OrdinalIgnoreCase) &&
                    string.Equals((string)x.Attribute("TargetType"), "Control", StringComparison.OrdinalIgnoreCase));
        }

        private static bool ReferencesAnyInstance(XElement element, ISet<string> instanceIds)
        {
            return element.DescendantsAndSelf().Attributes().Any(attribute =>
                (attribute.Name.LocalName.Equals("InstanceID", StringComparison.OrdinalIgnoreCase) ||
                 attribute.Name.LocalName.Equals("TargetInstanceID", StringComparison.OrdinalIgnoreCase) ||
                 attribute.Name.LocalName.Equals("SourceInstanceID", StringComparison.OrdinalIgnoreCase)) &&
                instanceIds.Contains(attribute.Value));
        }

        private static bool ReferencesFrameworkSource(XElement element, ISet<string> instanceIds)
        {
            return element.DescendantsAndSelf().Attributes().Any(attribute =>
                (attribute.Name.LocalName.Equals("InstanceID", StringComparison.OrdinalIgnoreCase) ||
                 attribute.Name.LocalName.Equals("SourceID", StringComparison.OrdinalIgnoreCase) ||
                 attribute.Name.LocalName.Equals("SourceInstanceID", StringComparison.OrdinalIgnoreCase)) &&
                instanceIds.Contains(attribute.Value));
        }

        internal static XElement EnsureFormLifecycleActions(XElement form, string eventName, string sourceName, string sourceDisplayName, string friendlyName)
        {
            var lifecycle = FindFormLifecycleEvent(form, eventName);
            var ns = form.Name.Namespace;
            if (lifecycle == null)
            {
                var state = RequiredChild(RequiredChild(form, "States"), "State");
                var events = state.Elements().FirstOrDefault(x => x.Name.LocalName == "Events");
                if (events == null) { events = new XElement(ns + "Events"); state.Add(events); }
                lifecycle = new XElement(ns + "Event",
                    new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()), new XAttribute("Type", "User"),
                    new XAttribute("SourceID", (string)form.Attribute("ID")), new XAttribute("SourceType", "Form"),
                    new XAttribute("SourceName", sourceName), new XAttribute("SourceDisplayName", sourceDisplayName),
                    new XElement(ns + "Name", eventName),
                    new XElement(ns + "Properties", Property(ns, "RuleFriendlyName", friendlyName, false), Property(ns, "Location", ChildValue(form, "Name") ?? (string)form.Attribute("Name") ?? string.Empty, false)),
                    new XElement(ns + "Handlers",
                        new XElement(ns + "Handler", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                            new XElement(ns + "Properties", Property(ns, "HandlerName", "IfLogicalHandler", false), Property(ns, "Location", "form", false)),
                            new XElement(ns + "Actions"))));
                events.Add(lifecycle);
            }
            var handlers = lifecycle.Elements().FirstOrDefault(x => x.Name.LocalName == "Handlers");
            if (handlers == null) { handlers = new XElement(ns + "Handlers"); lifecycle.Add(handlers); }
            var handler = handlers.Elements().FirstOrDefault(x => x.Name.LocalName == "Handler");
            if (handler == null)
            {
                handler = new XElement(ns + "Handler", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                    new XElement(ns + "Properties", Property(ns, "HandlerName", "IfLogicalHandler", false), Property(ns, "Location", "form", false)));
                handlers.Add(handler);
            }
            var actions = handler.Elements().FirstOrDefault(x => x.Name.LocalName == "Actions");
            if (actions == null) { actions = new XElement(ns + "Actions"); handler.Add(actions); }
            return actions;
        }

        private static XElement FindFormLifecycleEvent(XElement form, string eventName)
        {
            return form.Descendants().FirstOrDefault(x => x.Name.LocalName == "Event" &&
                string.Equals((string)x.Attribute("Type"), "User", StringComparison.OrdinalIgnoreCase) &&
                string.Equals((string)x.Attribute("SourceType"), "Form", StringComparison.OrdinalIgnoreCase) &&
                string.Equals(ChildValue(x, "Name"), eventName, StringComparison.OrdinalIgnoreCase));
        }

        internal static XElement BuildRuleCall(XNamespace ns, string instanceId, Guid eventDefinitionId, string displayValue, string designTemplate, IDictionary<string, string> parameters)
        {
            var properties = new XElement(ns + "Properties", Property(ns, "Location", "Form", false),
                new XElement(ns + "Property", new XElement(ns + "Name", "EventID"), new XElement(ns + "DisplayValue", displayValue), new XElement(ns + "Value", eventDefinitionId.ToString())));
            if (!string.IsNullOrWhiteSpace(designTemplate)) properties.Add(Property(ns, "DesignTemplate", designTemplate, false));
            var action = new XElement(ns + "Action", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                new XAttribute("Type", "Execute"), new XAttribute("ExecutionType", "Synchronous"), new XAttribute("InstanceID", instanceId), properties);
            if (parameters != null && parameters.Count > 0)
            {
                var bindings = new XElement(ns + "Parameters");
                foreach (var binding in parameters)
                    bindings.Add(new XElement(ns + "Parameter", new XAttribute("SourceID", "Sources"), new XAttribute("SourceType", "Value"),
                        new XAttribute("TargetInstanceID", instanceId), new XAttribute("TargetID", binding.Key), new XAttribute("TargetName", binding.Key),
                        new XAttribute("TargetType", "ViewParameter"), new XAttribute("IsRequired", "True"),
                        new XElement(ns + "SourceValue", new XAttribute(XNamespace.Xml + "space", "preserve"), binding.Value ?? string.Empty)));
                action.Add(bindings);
            }
            return action;
        }

        private static void RemoveRuleCall(XElement actions, string instanceId, Guid eventDefinitionId)
        {
            foreach (var action in actions.Elements().Where(x => IsRuleCall(x, instanceId, eventDefinitionId)).ToList()) action.Remove();
        }

        private static XElement FindRuleCall(XElement owner, string instanceId, Guid eventDefinitionId)
        {
            return owner.Descendants().FirstOrDefault(x => x.Name.LocalName == "Action" && IsRuleCall(x, instanceId, eventDefinitionId));
        }

        private static bool IsRuleCall(XElement action, string instanceId, Guid eventDefinitionId)
        {
            return string.Equals((string)action.Attribute("Type"), "Execute", StringComparison.OrdinalIgnoreCase) &&
                   string.Equals((string)action.Attribute("InstanceID"), instanceId, StringComparison.OrdinalIgnoreCase) &&
                   string.Equals(ReadActionProperty(action, "EventID"), eventDefinitionId.ToString(), StringComparison.OrdinalIgnoreCase);
        }

        private static string ReadActionProperty(XElement action, string name)
        {
            return action.Elements().Where(x => x.Name.LocalName == "Properties").SelectMany(x => x.Elements())
                .Where(x => x.Name.LocalName == "Property" && string.Equals(ChildValue(x, "Name"), name, StringComparison.OrdinalIgnoreCase))
                .Select(x => ChildValue(x, "Value")).FirstOrDefault();
        }

        private static void ApplyViewTitles(XElement form, FormDefinition definition)
        {
            var controls = RequiredChild(form, "Controls");
            foreach (var viewName in definition.Views)
            {
                var item = form.Descendants().FirstOrDefault(x => x.Name.LocalName == "Item" && string.Equals((string)x.Attribute("ViewName"), viewName, StringComparison.OrdinalIgnoreCase));
                if (item == null) throw new CliException("Generated form '" + definition.Name + "' has no layout item for view '" + viewName + "'.");
                var id = (string)item.Attribute("ID");
                var control = controls.Elements().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("ID"), id, StringComparison.OrdinalIgnoreCase));
                if (control == null) throw new CliException("Generated form '" + definition.Name + "' has no AreaItem control for view '" + viewName + "'.");
                SetProperty(control, "Title", definition.ResolveViewTitle(viewName));
                foreach (var pair in ViewInstanceSettings.Properties(definition, viewName)) SetProperty(control, pair.Key, pair.Value);
            }
        }

        private static void VerifyViewTitles(XElement form, FormDefinition definition)
        {
            var controls = RequiredChild(form, "Controls");
            foreach (var viewName in definition.Views)
            {
                var item = form.Descendants().FirstOrDefault(x => x.Name.LocalName == "Item" && string.Equals((string)x.Attribute("ViewName"), viewName, StringComparison.OrdinalIgnoreCase));
                if (item == null) throw new CliException("K2 Form '" + definition.Name + "' has no layout item for view '" + viewName + "'.");
                var id = (string)item.Attribute("ID");
                var control = controls.Elements().FirstOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("ID"), id, StringComparison.OrdinalIgnoreCase));
                if (control == null) throw new CliException("K2 Form '" + definition.Name + "' has no AreaItem control for view '" + viewName + "'.");
                var expected = definition.ResolveViewTitle(viewName);
                foreach (var pair in ViewInstanceSettings.Properties(definition, viewName))
                    if (!string.Equals(ReadProperty(control,pair.Key),pair.Value,StringComparison.OrdinalIgnoreCase))
                        throw new CliException("Unexpected " + pair.Key + " on " + definition.Name + " for " + viewName);
                var actual = ReadProperty(control, "Title") ?? string.Empty;
                if (!string.Equals(actual, expected, StringComparison.Ordinal))
                    throw new CliException("K2 Form '" + definition.Name + "' view '" + viewName + "' has title '" + actual + "', expected '" + expected + "'.");
            }
        }

        private static XElement BuildPanelControl(XNamespace ns, string id, string name)
        {
            return new XElement(ns + "Control",
                new XAttribute("ID", id), new XAttribute("Type", "Panel"),
                new XElement(ns + "Name", name), new XElement(ns + "DisplayName", name),
                new XElement(ns + "Properties",
                    Property(ns, "ControlName", name, true),
                    Property(ns, "Title", name, true)));
        }

        private static XElement BuildWorklistArea(XElement form, XElement controls, FormTabDefinition tab, string formName)
        {
            var ns = form.Name.Namespace;
            var worklist = tab.Worklist;
            var controlId = NewId();
            var areaId = NewId();
            var itemId = NewId();
            var controlName = tab.Name.EndsWith("Worklist", StringComparison.OrdinalIgnoreCase) ? tab.Name : tab.Name + " Worklist";

            controls.Add(new XElement(ns + "Control",
                new XAttribute("ID", controlId), new XAttribute("Type", "Worklist"),
                new XElement(ns + "Name", controlName), new XElement(ns + "DisplayName", controlName),
                new XElement(ns + "Properties",
                    Property(ns, "ControlName", controlName, true),
                    Property(ns, "Text", controlName, true),
                    Property(ns, "FilterGrouping", worklist.ProcessFolder==null?"(Default)":"(Custom)", true),
                    worklist.ProcessFolder==null?null:Property(ns,"FilterGroupingString",worklist.FolderFilter(),true),
                    Property(ns, "RefreshInterval", worklist.RefreshIntervalSeconds.ToString(), true),
                    Property(ns, "showToolBar", Bool(worklist.ShowToolbar), true),
                    Property(ns, "showFilter", Bool(worklist.ShowFilter), true),
                    Property(ns, "showSearch", Bool(worklist.ShowSearch), true),
                    Property(ns, "enableSearch", Bool(worklist.EnableSearch), true),
                    Property(ns, "Width", "100%", true),
                    Property(ns, "Rows", worklist.Rows.ToString(), true),
                    Property(ns, "WatermarkText", "No tasks to display", true),
                    Property(ns, "Height", worklist.Height, true),
                    Property(ns, "ViewType", "Grid", false),
                    Property(ns, "ColumnLayoutConfiguration", "Grid", false),
                    Property(ns, "ColumnLayoutConfigurationValueHolder", "[{\"key\":\"Folio\",\"value\":\"Folio\",\"width\":null},{\"key\":\"EventStartDate\",\"value\":\"Task Start Date\",\"width\":null},{\"key\":\"ProcessName\",\"value\":\"Workflow Name\",\"width\":null}]", false),
                    Property(ns, "ActionMenuItemData", string.Join(",", worklist.Actions.ToArray()), false))));
            controls.Add(BasicControl(ns, areaId, "Area", tab.Name + " Area"));
            controls.Add(BasicControl(ns, itemId, "AreaItem", tab.Name + " Area Item"));
            AddWorklistClickRule(form, formName, tab.Name, controlId, controlName, worklist.OpenTaskInNewWindow);

            return new XElement(ns + "Area", new XAttribute("ID", areaId),
                new XElement(ns + "Items",
                    new XElement(ns + "Item", new XAttribute("ID", itemId),
                        new XElement(ns + "Canvas", new XElement(ns + "Control", new XAttribute("ID", controlId))))));
        }

        private static XElement BuildWorkflowStartArea(XElement form, XElement controls, FormDefinition definition)
        {
            var ns = form.Name.Namespace;
            var button = definition.WorkflowStartButton;
            var tableId = NewId(); var rowId = NewId(); var cellId = NewId(); var buttonId = NewId();
            var areaId = NewId(); var itemId = NewId();
            controls.Add(new XElement(ns + "Control", new XAttribute("ID", tableId), new XAttribute("Type", "Table"),
                new XElement(ns + "Name", "tblWorkflowActions"), new XElement(ns + "DisplayName", "Workflow Actions"),
                new XElement(ns + "Properties", Property(ns, "ControlName", "tblWorkflowActions", true), Property(ns, "IsResponsive", "true", true))));
            controls.Add(BasicControl(ns, rowId, "Row", "Workflow Actions Row"));
            controls.Add(FormActionAlignment.CellControl(ns, cellId, "Workflow Actions Cell",
                FormActionAlignment.Right));
            controls.Add(new XElement(ns + "Control", new XAttribute("ID", buttonId), new XAttribute("Type", "Button"),
                new XElement(ns + "Name", button.Name), new XElement(ns + "DisplayName", button.Name),
                new XElement(ns + "Properties", Property(ns, "ControlName", button.Name, true), Property(ns, "Text", button.Text, true), Property(ns, "ButtonStyle", "mainaction", true))));
            controls.Add(BasicControl(ns, areaId, "Area", "Workflow Actions Area"));
            controls.Add(BasicControl(ns, itemId, "AreaItem", "Workflow Actions Area Item"));
            AddWorkflowStartRule(form, definition, buttonId);
            return new XElement(ns + "Area", new XAttribute("ID", areaId),
                new XElement(ns + "Items", new XElement(ns + "Item", new XAttribute("ID", itemId),
                    new XElement(ns + "Canvas", new XElement(ns + "Control", new XAttribute("ID", tableId), new XAttribute("LayoutType", "Grid"),
                        new XElement(ns + "Columns", new XElement(ns + "Column", new XAttribute("ID", NewId()), new XAttribute("Size", "100%"))),
                        new XElement(ns + "Rows", new XElement(ns + "Row", new XAttribute("ID", rowId),
                            new XElement(ns + "Cells", new XElement(ns + "Cell", new XAttribute("ID", cellId), new XElement(ns + "Control", new XAttribute("ID", buttonId)))))))))));
        }

        private static void AddWorkflowStartRule(XElement form, FormDefinition definition, string buttonId)
        {
            var ns = form.Name.Namespace;
            var events = RequiredChild(RequiredChild(form, "States"), "State").Elements().FirstOrDefault(x => x.Name.LocalName == "Events");
            if (events == null) { events = new XElement(ns + "Events"); RequiredChild(RequiredChild(form, "States"), "State").Add(events); }
            var button = definition.WorkflowStartButton;
            events.Add(ControlRuleDefinition.BuildSystemEvent(ns, buttonId, "OnClick"));
            events.Add(new XElement(ns + "Event", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                new XAttribute("Type", "User"), new XAttribute("SourceID", buttonId), new XAttribute("SourceType", "Control"),
                new XAttribute("SourceName", button.Name), new XAttribute("SourceDisplayName", button.Name),
                new XElement(ns + "Name", "OnClick"),
                new XElement(ns + "Properties", Property(ns, "RuleFriendlyName", "When " + button.Name + " is Clicked", false), Property(ns, "Location", definition.Name + " / " + button.Tab, false)),
                new XElement(ns + "Handlers", new XElement(ns + "Handler", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                    new XElement(ns + "Properties", Property(ns, "HandlerName", "IfLogicalHandler", false), Property(ns, "Location", "form", false)), new XElement(ns + "Actions")))));
        }

        private static void VerifyWorkflowStartButton(XElement form, XElement controls, XElement panel, FormDefinition definition)
        {
            var button = definition.WorkflowStartButton;
            var control = controls.Elements().SingleOrDefault(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("Type"), "Button", StringComparison.OrdinalIgnoreCase) && string.Equals(ChildValue(x, "Name"), button.Name, StringComparison.OrdinalIgnoreCase));
            if (control == null) throw new CliException("K2 Form '" + definition.Name + "' has no workflow start button '" + button.Name + "'.");
            if (!string.Equals(ReadProperty(control, "Text"), button.Text, StringComparison.Ordinal)) throw new CliException("K2 Form '" + definition.Name + "' workflow start button text is incorrect.");
            var id = (string)control.Attribute("ID");
            if (!panel.Descendants().Any(x => x.Name.LocalName == "Control" && string.Equals((string)x.Attribute("ID"), id, StringComparison.OrdinalIgnoreCase))) throw new CliException("K2 Form '" + definition.Name + "' workflow start button is not on tab '" + button.Tab + "'.");
            FormActionAlignment.VerifyButtonCell(panel, controls, id, FormActionAlignment.Right,
                "K2 Form '" + definition.Name + "' workflow start button '" + button.Name + "'");
            var baseState = RequiredChild(RequiredChild(form, "States"), "State");
            var clickRules = baseState.Descendants().Where(x => x.Name.LocalName == "Event" &&
                string.Equals((string)x.Attribute("Type"), "User", StringComparison.OrdinalIgnoreCase) &&
                string.Equals((string)x.Attribute("SourceID"), id, StringComparison.OrdinalIgnoreCase) &&
                string.Equals(ChildValue(x, "Name"), "OnClick", StringComparison.OrdinalIgnoreCase)).ToList();
            if (clickRules.Count != 1) throw new CliException("K2 Form '" + definition.Name + "' workflow start button must have exactly one OnClick rule.");
            ControlRuleDefinition.VerifySystemEvent(baseState, id, "OnClick",
                "K2 Form '" + definition.Name + "' workflow start button");
        }

        private static XElement BasicControl(XNamespace ns, string id, string type, string name)
        {
            return new XElement(ns + "Control", new XAttribute("ID", id), new XAttribute("Type", type),
                new XElement(ns + "Name", name), new XElement(ns + "DisplayName", name),
                new XElement(ns + "Properties", Property(ns, "ControlName", name, true)));
        }

        private static void AddWorklistClickRule(XElement form, string formName, string tabName, string controlId, string controlName, bool newWindow)
        {
            var ns = form.Name.Namespace;
            var state = RequiredChild(RequiredChild(form, "States"), "State");
            var events = state.Elements().FirstOrDefault(x => x.Name.LocalName == "Events");
            if (events == null)
            {
                events = new XElement(ns + "Events");
                state.Add(events);
            }
            events.Add(new XElement(ns + "Event",
                new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                new XAttribute("Type", "User"), new XAttribute("SourceID", controlId), new XAttribute("SourceType", "Control"), new XAttribute("SourceName", controlName),
                new XElement(ns + "Name", "Clicked"),
                new XElement(ns + "Properties", Property(ns, "RuleFriendlyName", "When " + controlName + " is Clicked", false), Property(ns, "Location", formName + " / " + tabName, false)),
                new XElement(ns + "Handlers",
                    new XElement(ns + "Handler", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()),
                        new XElement(ns + "Properties", Property(ns, "HandlerName", "IfLogicalHandler", false), Property(ns, "Location", "form", false)),
                        new XElement(ns + "Actions",
                            new XElement(ns + "Action", new XAttribute("ID", NewId()), new XAttribute("DefinitionID", NewId()), new XAttribute("Type", "Navigate"), new XAttribute("ExecutionType", "Synchronous"),
                                new XElement(ns + "Properties", Property(ns, "Url", "baseURL", false), Property(ns, "Target", newWindow ? "_blank" : "_self", false), Property(ns, "Location", "Form", false)),
                                new XElement(ns + "Parameters", BuildNavigateParameter(ns, controlId, controlName, "BaseURL", true), BuildNavigateParameter(ns, controlId, controlName, "BrowserNavigateDialogResizable", false), BuildNavigateParameter(ns, controlId, controlName, "BrowserNavigateDialogCenter", false), BuildNavigateParameter(ns, controlId, controlName, "BrowserNavigateDialogStatus", false))))))));
        }

        private static XElement BuildNavigateParameter(XNamespace ns, string controlId, string controlName, string target, bool url)
        {
            XElement source;
            if (url)
            {
                source = new XElement(ns + "Source", new XAttribute("SourceID", "data"), new XAttribute("SourceName", "data"),
                    new XAttribute("SourceDisplayName", "Worklist item URL"), new XAttribute("SourceType", "ControlProperty"),
                    new XAttribute("SourcePath", controlId), new XAttribute("SourcePathName", controlName),
                    new XAttribute("ValidationStatus", "Auto"), new XAttribute("ValidationMessages", "PropertyExpressionSource,ControlTypeProperty,Auto,,data,Worklist item URL"));
            }
            else source = new XElement(ns + "Source", new XAttribute("SourceType", "Value"), "yes");
            return new XElement(ns + "Parameter", new XAttribute("SourceID", "Sources"), new XAttribute("SourceType", "Value"),
                new XAttribute("TargetID", target), new XAttribute("TargetName", target), new XAttribute("TargetType", "Value"),
                new XElement(ns + "SourceValue", new XAttribute(XNamespace.Xml + "space", "preserve"), source));
        }

        private static void VerifyWorklist(XElement form, XElement controls, XElement panel, FormDefinition formDefinition, FormTabDefinition tab)
        {
            var references = new HashSet<string>(panel.Descendants()
                .Where(x => x.Name.LocalName == "Control" && x.Attribute("ID") != null)
                .Select(x => (string)x.Attribute("ID")), StringComparer.OrdinalIgnoreCase);
            var matches = controls.Elements().Where(x => x.Name.LocalName == "Control" &&
                string.Equals((string)x.Attribute("Type"), "Worklist", StringComparison.OrdinalIgnoreCase) &&
                references.Contains((string)x.Attribute("ID"))).ToArray();
            if (matches.Length != 1)
                throw new CliException("K2 Form '" + formDefinition.Name + "' tab '" + tab.Name + "' does not contain a native Worklist control.");
            var control = matches[0];
            var controlId = (string)control.Attribute("ID");
            AssertProperty(control, "Rows", tab.Worklist.Rows.ToString(), formDefinition, tab);
            if(tab.Worklist.ProcessFolder!=null)AssertProperty(control,"FilterGroupingString",tab.Worklist.FolderFilter(),formDefinition,tab);
            AssertProperty(control, "RefreshInterval", tab.Worklist.RefreshIntervalSeconds.ToString(), formDefinition, tab);
            AssertProperty(control, "showToolBar", Bool(tab.Worklist.ShowToolbar), formDefinition, tab);
            AssertProperty(control, "showFilter", Bool(tab.Worklist.ShowFilter), formDefinition, tab);
            AssertProperty(control, "showSearch", Bool(tab.Worklist.ShowSearch), formDefinition, tab);
            AssertProperty(control, "enableSearch", Bool(tab.Worklist.EnableSearch), formDefinition, tab);
            AssertProperty(control, "Height", tab.Worklist.Height, formDefinition, tab);
            AssertProperty(control, "ActionMenuItemData", string.Join(",", tab.Worklist.Actions.ToArray()), formDefinition, tab);
            var navigate = form.Descendants().FirstOrDefault(x => x.Name.LocalName == "Event" && string.Equals((string)x.Attribute("SourceID"), controlId, StringComparison.OrdinalIgnoreCase) && x.Descendants().Any(a => a.Name.LocalName == "Action" && string.Equals((string)a.Attribute("Type"), "Navigate", StringComparison.OrdinalIgnoreCase)));
            if (navigate == null || !navigate.Descendants().Any(x => x.Name.LocalName == "Source" && string.Equals((string)x.Attribute("SourcePath"), controlId, StringComparison.OrdinalIgnoreCase)))
                throw new CliException("K2 Form '" + formDefinition.Name + "' Worklist tab '" + tab.Name + "' has no click-to-open-task rule.");
        }

        private static XElement Property(XNamespace ns, string name, string value, bool includeDisplayValues)
        {
            var property = new XElement(ns + "Property", new XElement(ns + "Name", name));
            if (includeDisplayValues)
            {
                property.Add(new XElement(ns + "DisplayValue", value));
                property.Add(new XElement(ns + "NameValue", value));
            }
            property.Add(new XElement(ns + "Value", value));
            return property;
        }

        private static void SetProperty(XElement control, string name, string value)
        {
            var properties = control.Elements().FirstOrDefault(x => x.Name.LocalName == "Properties");
            if (properties == null)
            {
                properties = new XElement(control.Name.Namespace + "Properties");
                control.Add(properties);
            }
            var property = properties.Elements().FirstOrDefault(x => x.Name.LocalName == "Property" && string.Equals(ChildValue(x, "Name"), name, StringComparison.OrdinalIgnoreCase));
            if (property == null)
            {
                properties.Add(Property(control.Name.Namespace, name, value, true));
                return;
            }
            SetChildValue(property, "DisplayValue", value);
            SetChildValue(property, "NameValue", value);
            SetChildValue(property, "Value", value);
        }

        private static string ReadProperty(XElement control, string name)
        {
            return control.Descendants().Where(x => x.Name.LocalName == "Property")
                .Where(x => string.Equals(ChildValue(x, "Name"), name, StringComparison.OrdinalIgnoreCase))
                .Select(x => ChildValue(x, "Value")).FirstOrDefault();
        }

        private static void SetChildValue(XElement parent, string name, string value)
        {
            var child = parent.Elements().FirstOrDefault(x => x.Name.LocalName == name);
            if (child == null)
            {
                child = new XElement(parent.Name.Namespace + name);
                parent.Add(child);
            }
            child.Value = value ?? string.Empty;
        }

        private static void AssertProperty(XElement control, string name, string expected, FormDefinition form, FormTabDefinition tab)
        {
            var actual = control.Descendants().Where(x => x.Name.LocalName == "Property")
                .Where(x => string.Equals(ChildValue(x, "Name"), name, StringComparison.OrdinalIgnoreCase))
                .Select(x => ChildValue(x, "Value")).FirstOrDefault();
            if (!string.Equals(actual, expected, StringComparison.OrdinalIgnoreCase))
                throw new CliException("K2 Form '" + form.Name + "' Worklist tab '" + tab.Name + "' has " + name + "='" + actual + "', expected '" + expected + "'.");
        }

        private static XElement RequiredChild(XElement parent, string name)
        {
            var child = parent.Elements().FirstOrDefault(x => x.Name.LocalName == name);
            if (child == null) throw new CliException("K2 form definition is missing " + name + ".");
            return child;
        }

        private static string ChildValue(XElement parent, string name)
        {
            var child = parent.Elements().FirstOrDefault(x => x.Name.LocalName == name);
            return child == null ? null : child.Value;
        }

        private static XDocument Parse(string xml)
        {
            try { return XDocument.Parse(xml, LoadOptions.PreserveWhitespace); }
            catch (Exception ex) { throw new CliException("K2 form definition is invalid XML: " + ex.Message); }
        }

        private static XElement FindForm(XDocument document)
        {
            var forms = document.Descendants().Where(x => x.Name.LocalName == "Form" && x.Attribute("ID") != null).ToList();
            if (forms.Count != 1) throw new CliException("K2 form definition must contain exactly one Form element; found " + forms.Count + ".");
            return forms[0];
        }

        private static string Bool(bool value) { return value ? "true" : "false"; }
        private static string NewId() { return Guid.NewGuid().ToString(); }
    }
}

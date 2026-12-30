using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace K2SmartFormsCli
{
    public sealed class SmartFormsManifest
    {
        [ManifestField(Min=1,Max=1)] public int? SchemaVersion { get; set; }
        public string DataAccessManifest { get; set; }
        [ManifestField(Required=true)] public string Name { get; set; }
        public K2ConnectionOptions K2 { get; set; }
        [ManifestField(Required=true)] public ApplicationOptions Application { get; set; }
        public VerificationOptions Verification { get; set; }

        public SmartFormsManifest()
        {
            K2 = new K2ConnectionOptions();
            Application = new ApplicationOptions();
            Verification = new VerificationOptions();
        }

        [ScriptIgnore]
        public string ManifestPath { get; private set; }

        public static SmartFormsManifest Load(string path)
        {
            if (string.IsNullOrWhiteSpace(path)) throw new CliException("Specify --manifest <path>.");
            var fullPath = Path.GetFullPath(path);
            if (!File.Exists(fullPath)) throw new CliException("Manifest not found: " + fullPath);

            SmartFormsManifest manifest;
            try
            {
                var serializer = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
                manifest = serializer.Deserialize<SmartFormsManifest>(File.ReadAllText(fullPath));
            }
            catch (Exception ex)
            {
                throw new CliException("Invalid manifest JSON: " + ManifestErrors.Explain(File.ReadAllText(fullPath), typeof(SmartFormsManifest), ex));
            }
            if (manifest == null) throw new CliException("Manifest is empty.");
            manifest.ManifestPath = fullPath;
            manifest.NormalizeAndValidate();
            return manifest;
        }

        // Collect independent local errors. Never proceed to deployment with an invalid item.
        private static void ValidateManifestItems<T>(IList<T> items,string path,List<string> failures,Action<T> validate)
        {
            for(int index=0;index<items.Count && failures.Count<12;index++)
            {
                try { validate(items[index]); }
                catch(CliException e)
                {
                    failures.Add(path+"["+index+"] "+e.Message);
                }
            }
        }

        private void NormalizeAndValidate()
        {
            if (K2 == null) K2 = new K2ConnectionOptions();
            if (Application == null) Application = new ApplicationOptions();
            if (Application.Initialization != null && Application.Initialization != "server" && Application.Initialization != "client")
                throw new CliException("application.initialization must be server or client.");
            if (Verification == null) Verification = new VerificationOptions();
            if (Application.Views == null) Application.Views = new List<ViewDefinition>();
            if (Application.Forms == null) Application.Forms = new List<FormDefinition>();
            if (Application.Lookups == null) Application.Lookups = new List<LookupSourceDefinition>();
            if (Application.CommonHeader != null)
            {
                if (Application.CommonHeader.Parameters == null) Application.CommonHeader.Parameters = new Dictionary<string, string>();
                if (Application.CommonHeader.ServerLoadControlTransfers == null) Application.CommonHeader.ServerLoadControlTransfers = new Dictionary<string, string>();
                if (Application.CommonHeader.ServerRules == null) Application.CommonHeader.ServerRules = new List<string>();
                if (!Application.CommonHeader.Enabled && string.IsNullOrWhiteSpace(Application.CommonHeader.Reason))
                    throw new CliException("application.commonHeader.reason is required when the environment common header is disabled.");
                if (Application.CommonHeader.Enabled && !string.IsNullOrWhiteSpace(Application.CommonHeader.View))
                {
                    if (Application.CommonHeader.Parameters.Keys.Any(string.IsNullOrWhiteSpace))
                        throw new CliException("application.commonHeader.parameters contains an empty parameter name.");
                    if (Application.CommonHeader.ServerLoadControlTransfers.Keys.Any(string.IsNullOrWhiteSpace))
                        throw new CliException("application.commonHeader.serverLoadControlTransfers contains an empty control name.");
                    EnsureUniqueValues(Application.CommonHeader.ServerRules, "common header server rule", "application.commonHeader");
                }
            }
            if (Verification.ExpectedViews == null) Verification.ExpectedViews = new List<string>();
            if (Verification.ExpectedForms == null) Verification.ExpectedForms = new List<string>();

            Require(Name, "name");
            Require(K2.Host, "k2.host");
            if (!string.IsNullOrWhiteSpace(Application.CategoryPath))
                throw new CliException("application.categoryPath is no longer supported. Use application.rootCategoryPath; the CLI creates Forms and Views subcategories.");
            Require(Application.RootCategoryPath, "application.rootCategoryPath");
            ValidateRootCategoryPath(Application.RootCategoryPath);
            Require(Application.Theme, "application.theme");
            if (K2.Port <= 0 || K2.Port > 65535) throw new CliException("k2.port must be between 1 and 65535.");
            if (!K2.Integrated)
            {
                Require(K2.UserName, "k2.userName");
                Require(K2.PasswordEnvironmentVariable, "k2.passwordEnvironmentVariable");
            }
            if (Application.Views.Count == 0) throw new CliException("application.views must contain at least one view.");
            if (Application.Forms.Count == 0) throw new CliException("application.forms must contain at least one form.");

            EnsureUnique(Application.Views.Select(x => x == null ? null : x.Name), "view");
            EnsureUnique(Application.Forms.Select(x => x == null ? null : x.Name), "form");
            EnsureUnique(Application.Lookups.Select(x => x == null ? null : x.Name), "lookup");

            foreach (var lookup in Application.Lookups)
            {
                if (lookup == null) throw new CliException("application.lookups cannot contain null entries.");
                Require(lookup.SmartObject, "lookup.smartObject");
                Require(lookup.Method, "lookup.method");
                Require(lookup.ValueProperty, "lookup.valueProperty");
                Require(lookup.DisplayProperty, "lookup.displayProperty");
            }

            var lookupNames = new HashSet<string>(Application.Lookups.Select(x => x.Name), StringComparer.OrdinalIgnoreCase);

            var failures=new List<string>();
            var viewNames=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            ValidateManifestItems(Application.Views,"application.views",failures,view=>
            {
                if (view == null) throw new CliException("application.views cannot contain null entries.");
                if (view.Properties == null) view.Properties = new List<string>();
                if (view.Methods == null) view.Methods = new List<string>();
                if (view.Options == null) view.Options = new List<string>();
                if (view.LookupControls == null) view.LookupControls = new List<LookupControlDefinition>();
                if (view.ReadOnlyProperties == null) view.ReadOnlyProperties = new List<string>();
                if (view.HiddenProperties == null) view.HiddenProperties = new List<string>();
                if (view.PropertyLabels == null) view.PropertyLabels = new Dictionary<string, string>();
                if (view.DefaultValues == null) view.DefaultValues = new Dictionary<string, string>();
                if (view.SingleLineProperties == null) view.SingleLineProperties = new List<string>();
                if (view.RequiredProperties == null) view.RequiredProperties = new List<string>();
                if (view.LookupRequiredProperties == null) view.LookupRequiredProperties = new List<string>();
                if (view.Validations == null) view.Validations = new List<FieldValidationDefinition>();
                if (view.ValidationMethods == null) view.ValidationMethods = new List<string>();
                if (view.Sections == null) view.Sections = new List<ViewSectionDefinition>();
                if (view.Help == null) view.Help = new List<ViewHelpDefinition>();
                if (view.HiddenVariables == null) view.HiddenVariables = new List<HiddenVariableDefinition>();
                if (view.Charts == null) view.Charts = new List<ViewChartDefinition>();
                if(!string.IsNullOrEmpty(view.RecordEditorKey) && (view.Type!="capture" || view.LayoutColumns!=4 ||
                   !view.ReadOnlyProperties.Contains(view.RecordEditorKey) || !view.Properties.Contains(view.RecordEditorKey) ||
                   view.Methods.Count!=4 || new[]{"Create","Load","Save","Delete"}.Except(view.Methods).Any()))
                    throw new CliException("Record editor requires a four-column SmartBox CRUD capture View with a read-only key.");
                if(view.QuoteSummary && (view.Type!="capture" || view.DefaultListMethod!="List" || view.ProjectTitle!=null ||
                    view.RoleMenu!=null || view.Properties==null || view.Properties.Count!=8 ||
                    new[]{"QuoteId","Revision","NextToken","Total","Stage","Notice","Editable","NeedReason"}.Except(view.Properties).Any()))
                    throw new CliException("Quote summary requires the exact EditQuote output schema.");
                if(view.BatchEditor && (view.Type!="capture" || view.DefaultListMethod!="List" || view.RoleMenu!=null || view.QuoteSummary ||
                    view.Properties==null || view.Properties.Count!=1 || view.Properties[0]!="DraftState"))
                    throw new CliException("Batch editor requires a dedicated DraftState capture View.");
                if(view.ProjectLinks!=null)
                {
                    if(string.IsNullOrWhiteSpace(view.ProjectTitle) || view.RoleMenu!=null ||
                       view.ProjectLinks.Count<1 || view.ProjectLinks.Count>ViewDefinition.MaxProjectLinks || view.ProjectLinks.Values.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=view.ProjectLinks.Count)
                        throw new CliException("Use 1-6 distinct projectLinks on a shared project header.");
                    foreach(var link in view.ProjectLinks)
                    {
                        if(string.IsNullOrWhiteSpace(link.Key) || link.Key.Length>50 || link.Key.Any(c=>c=='<' || c=='>' || char.IsControl(c)) ||
                           string.IsNullOrWhiteSpace(link.Value) || !link.Value.StartsWith(Application.SolutionCode+".",StringComparison.Ordinal) ||
                           Application.Forms.Any(t=>t.SubformEditor!=null && t.SubformEditor.Target==link.Value))
                            throw new CliException("Check plain captions and local, standalone Form targets in projectLinks.");
                        FormPreFillRules.ValidateNavigation(new FormDefinition{Name=view.Name,NavigateToForm=link.Value},Application.Forms,Verification.RuntimeBaseUrl);
                    }
                }
                if(view.RoleMenu!=null){
                    if(view.Type!="capture" || view.DefaultListMethod!="List" || !view.RoleMenu.ContainsKey("Requester") || view.RoleMenu.Count>8)
                        throw new CliException("roleMenu requires capture, List and Requester.");
                    foreach(var pair in view.RoleMenu){
                        if(!System.Text.RegularExpressions.Regex.IsMatch(pair.Key,"^[A-Za-z][A-Za-z0-9]{0,31}$") || string.IsNullOrWhiteSpace(pair.Value))
                            throw new CliException("Invalid roleMenu key or destination.");
                        FormPreFillRules.ValidateNavigation(new FormDefinition{Name=view.Name,NavigateToForm=pair.Value},Application.Forms,Verification.RuntimeBaseUrl);
                    }
                }
                if (view.MetricCards == null) view.MetricCards = new List<ViewMetricCardDefinition>();
                if (view.LifecycleTrackers == null) view.LifecycleTrackers = new List<ViewLifecycleDefinition>();
                if (view.WebComponents == null) view.WebComponents = new List<ViewWebComponentDefinition>();
                RequireArtifactName(view.Name, "view.name");
                RejectVersionToken(view.Name, "view.name");
                Require(view.SmartObject, "view.smartObject");
                view.Type = (view.Type ?? string.Empty).Trim().ToLowerInvariant();
                if (!AllowedViewTypes.Contains(view.Type))
                    throw new CliException("Unsupported view type '" + view.Type + "' for " + view.Name + ".");
                if (!view.LayoutColumns.HasValue)
                    view.LayoutColumns = 2;
                if (view.Type == "capture" && view.LayoutColumns == 4 &&
                    !view.Options.Contains("labels-left", StringComparer.OrdinalIgnoreCase))
                    view.Options.Add("labels-left");
                if (view.Type == "capture" &&
                    !view.Options.Contains("colon-labels", StringComparer.OrdinalIgnoreCase))
                    view.Options.Add("colon-labels");
                ValidateValues(view.Options, AllowedViewOptions, "view option", view.Name);
                EnsureUniqueValues(view.Properties, "property", view.Name);
                EnsureUniqueValues(view.Methods, "method", view.Name);
                EnsureUniqueValues(view.ReadOnlyProperties, "read-only property", view.Name);
                EnsureUniqueValues(view.HiddenProperties, "hidden property", view.Name);
                EnsureUniqueValues(view.SingleLineProperties, "single-line property", view.Name);
                EnsureUniqueValues(view.RequiredProperties, "required property", view.Name);
                EnsureUniqueValues(view.LookupRequiredProperties, "lookup-required property", view.Name);
                EnsureUniqueValues(view.Validations.Select(x => x == null ? null : x.Property), "validation property", view.Name);
                EnsureUniqueValues(view.ValidationMethods, "validation method", view.Name);
                foreach (var validation in view.Validations)
                {
                    if (validation == null) throw new CliException("View '" + view.Name + "' validations cannot contain null entries.");
                    Require(validation.Property, "view.validations.property");
                    validation.Format = (validation.Format ?? string.Empty).Trim().ToLowerInvariant();
                    if (!string.IsNullOrWhiteSpace(validation.Format) &&
                        !new[] { "email", "phone", "url", "guid" }.Contains(validation.Format, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' validation format must be email, phone, url, or guid: " + validation.Property);
                    if (validation.MinLength.HasValue && validation.MinLength.Value < 1)
                        throw new CliException("View '" + view.Name + "' validation minLength must be positive: " + validation.Property);
                    if (validation.MaxLength.HasValue && validation.MaxLength.Value < 1)
                        throw new CliException("View '" + view.Name + "' validation maxLength must be positive: " + validation.Property);
                    if (validation.MinLength.HasValue && validation.MaxLength.HasValue &&
                        validation.MinLength.Value > validation.MaxLength.Value)
                        throw new CliException("View '" + view.Name + "' validation minLength cannot exceed maxLength: " + validation.Property);
                    if (validation.MustBeTrue &&
                        (validation.MinLength.HasValue || validation.MaxLength.HasValue ||
                         validation.Minimum.HasValue || validation.Maximum.HasValue ||
                         !string.IsNullOrWhiteSpace(validation.Pattern) || !string.IsNullOrWhiteSpace(validation.Format)))
                        throw new CliException("View '" + view.Name + "' mustBeTrue validation cannot be combined with text constraints: " + validation.Property);
                    if (validation.Minimum.HasValue && validation.Maximum.HasValue &&
                        validation.Minimum.Value > validation.Maximum.Value)
                        throw new CliException("View '" + view.Name + "' validation minimum cannot exceed maximum: " + validation.Property);
                    if (validation.Minimum.HasValue && validation.Maximum.HasValue &&
                        validation.Minimum.Value == validation.Maximum.Value &&
                        (validation.ExclusiveMinimum || validation.ExclusiveMaximum))
                        throw new CliException("View '" + view.Name + "' exclusive numeric validation has an empty range: " + validation.Property);
                    if (validation.ExclusiveMinimum && !validation.Minimum.HasValue)
                        throw new CliException("View '" + view.Name + "' exclusiveMinimum requires minimum: " + validation.Property);
                    if (validation.ExclusiveMaximum && !validation.Maximum.HasValue)
                        throw new CliException("View '" + view.Name + "' exclusiveMaximum requires maximum: " + validation.Property);
                    if (!validation.Required && !validation.MustBeTrue && !validation.MinLength.HasValue &&
                        !validation.MaxLength.HasValue && !validation.Minimum.HasValue && !validation.Maximum.HasValue &&
                        string.IsNullOrWhiteSpace(validation.Pattern) &&
                        string.IsNullOrWhiteSpace(validation.Format) && validation.AllowedTypes == null)
                        throw new CliException("View '" + view.Name + "' validation must declare required, mustBeTrue, minLength, maxLength, pattern, format, or allowedTypes: " + validation.Property);
                    if ((validation.MinLength.HasValue || validation.Minimum.HasValue || validation.Maximum.HasValue ||
                         validation.MustBeTrue || !string.IsNullOrWhiteSpace(validation.Pattern) ||
                         !string.IsNullOrWhiteSpace(validation.Format)) && string.IsNullOrWhiteSpace(validation.Message))
                        throw new CliException("View '" + view.Name + "' validation message is required for minLength, numeric, pattern, format, and mustBeTrue constraints: " + validation.Property);
                    FieldValidationDefinitionXml.ValidatePatternSyntax(validation);
                    if ((validation.AllowedTypes != null || validation.MaxFileKiB != 0) &&
                        !RuntimeState.ValidFileLimit(validation.AllowedTypes, validation.MaxFileKiB))
                        throw new CliException("View '" + view.Name + "' file limits need allowedTypes as lowercase extensions separated by commas and a positive maxFileKiB: " + validation.Property);
                    if ((validation.Required || validation.MustBeTrue) &&
                        !view.RequiredProperties.Contains(validation.Property, StringComparer.OrdinalIgnoreCase))
                        view.RequiredProperties.Add(validation.Property);
                }
                foreach (var method in view.ValidationMethods)
                    if (!view.Methods.Contains(method, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' validationMethods entry is not selected in view.methods: " + method);
                EnsureUniqueValues(view.HiddenVariables.Select(x => x == null ? null : x.Name), "hidden variable", view.Name);
                foreach (var variable in view.HiddenVariables)
                {
                    if (variable == null) throw new CliException("View '" + view.Name + "' hiddenVariables cannot contain null entries.");
                    Require(variable.Name, "view.hiddenVariables.name");
                    Require(variable.DataType, "view.hiddenVariables.dataType");
                }
                RuntimeState.ValidateFields(view);
                RuntimeState.ValidatePanel(view);
                if(view.Guidance==null)view.Guidance=new List<GuidanceDefinition>();
                EnsureUniqueValues(view.Guidance.Select(g=>g==null?null:g.Name),"guidance control",view.Name);
                foreach(var g in view.Guidance)
                    if(g==null || view.Type!="capture" || view.ProjectTitle!=null || string.IsNullOrWhiteSpace(g.Name) ||
                        !view.Properties.Contains(g.Property) || view.HiddenProperties.Contains(g.Property) ||
                        string.IsNullOrWhiteSpace(g.Value) || string.IsNullOrWhiteSpace(g.Text))
                        throw new CliException("Guidance requires a visible capture property, unique name, text and comparison value.");
                if (view.ProjectTitle != null && (view.Type != "capture" || string.IsNullOrWhiteSpace(view.ProjectTitle)))
                    throw new CliException("A project header requires a capture shell and nonempty projectTitle.");
                EnsureUniqueValues(view.Charts.Select(x => x == null ? null : x.Name), "chart", view.Name);
                foreach (var chart in view.Charts)
                {
                    if (chart == null) throw new CliException("View '" + view.Name + "' charts cannot contain null entries.");
                    Require(chart.Name, "view.charts.name"); Require(chart.Title, "view.charts.title");
                    Require(chart.CategoryProperty, "view.charts.categoryProperty"); Require(chart.ValueProperty, "view.charts.valueProperty");
                    chart.Type = (chart.Type ?? "column").Trim().ToLowerInvariant();
                    if (!ViewChartDefinition.Controls.Split('|').Contains(chart.ControlType))
                        throw new CliException("Use GenericChart or DynamicChart on "+view.Name+".");
                    if(chart.ValueDecimals.HasValue && chart.ControlType!="DynamicChart")
                        throw new CliException(chart.Name+" uses GenericChart by default. Omit valueDecimals for interactive filtering. Only DynamicChart with showLabels=true supports valueDecimals.");
                    if(chart.ValueDecimals.HasValue && (chart.ValueDecimals.Value<0 || chart.ValueDecimals.Value>ViewChartDefinition.MaxDecimals || !chart.ShowLabels))
                        throw new CliException("Use valueDecimals from 0 to "+ViewChartDefinition.MaxDecimals+" with showLabels=true on "+chart.Name+".");
                    if (String.Equals(chart.CategoryProperty,chart.ValueProperty,StringComparison.OrdinalIgnoreCase) || String.IsNullOrWhiteSpace(view.DefaultListMethod) ||
                        (chart.ControlType=="DynamicChart" && (view.Charts.Count!=1 || !new[]{"column","line","bar"}.Contains(chart.Type))))
                        throw new CliException("Use a List method and separate category and metric fields. DynamicChart supports a single column, line or bar visual in this builder.");
                    if (!AllowedChartTypes.Contains(chart.Type)) throw new CliException("Unsupported chart type '" + chart.Type + "' for " + view.Name + ".");
                    if (view.Type != "capture") throw new CliException("View '" + view.Name + "' charts require a capture View.");
                    if (!view.Properties.Contains(chart.CategoryProperty, StringComparer.OrdinalIgnoreCase) || !view.Properties.Contains(chart.ValueProperty, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' chart properties must be selected in view.properties: " + chart.CategoryProperty + ", " + chart.ValueProperty);
                    if (chart.Height < ViewChartDefinition.MinHeight || chart.Height > ViewChartDefinition.MaxHeight) throw new CliException("View '" + view.Name + "' chart height must be between "+ViewChartDefinition.MinHeight+" and "+ViewChartDefinition.MaxHeight+" pixels.");
                }
                if (view.MetricCards.Count>0 && (view.Charts.Count>0 || String.IsNullOrEmpty(view.DefaultListMethod)))
                    throw new CliException("Keep metric cards on a separate capture View with a List method.");
                EnsureUniqueValues(view.MetricCards.Select(x => x == null ? null : x.Property), "metric card property", view.Name);
                foreach (var card in view.MetricCards)
                {
                    if (card == null) throw new CliException("View '" + view.Name + "' metricCards cannot contain null entries.");
                    Require(card.Property, "view.metricCards.property"); Require(card.Label, "view.metricCards.label");
                    if (view.Type != "capture") throw new CliException("View '" + view.Name + "' metricCards require a capture View so their card layout is rendered natively.");
                    if (!view.Properties.Contains(card.Property, StringComparer.OrdinalIgnoreCase)) throw new CliException("View '" + view.Name + "' metric card property must be selected in view.properties: " + card.Property);
                    if (!AllowedMetricTones.Contains((card.Tone ?? "neutral").Trim().ToLowerInvariant())) throw new CliException("Unsupported metric card tone '" + card.Tone + "' for " + view.Name + ".");
                }
                if (view.MetricCards.Count > 6) throw new CliException("View '" + view.Name + "' supports at most six metric cards.");
                EnsureUniqueValues(view.LifecycleTrackers.Select(x => x == null ? null : x.Property), "lifecycle tracker property", view.Name);
                foreach (var tracker in view.LifecycleTrackers)
                {
                    if (tracker == null) throw new CliException("View '" + view.Name + "' lifecycleTrackers cannot contain null entries.");
                    Require(tracker.Property, "view.lifecycleTrackers.property"); Require(tracker.Name, "view.lifecycleTrackers.name");
                    if (view.Type != "capture") throw new CliException("View '" + view.Name + "' lifecycleTrackers currently require type capture.");
                    if (!view.Properties.Contains(tracker.Property, StringComparer.OrdinalIgnoreCase)) throw new CliException("View '" + view.Name + "' lifecycle tracker property must be selected in view.properties: " + tracker.Property);
                    if (tracker.Stages == null || tracker.Stages.Count < 2) throw new CliException("View '" + view.Name + "' lifecycle tracker requires at least two stages.");
                    EnsureUniqueValues(tracker.Stages.Select(x => x == null ? null : x.Code), "lifecycle stage code", view.Name);
                    foreach (var stage in tracker.Stages) { if (stage == null) throw new CliException("View '" + view.Name + "' lifecycle tracker stages cannot contain null entries."); Require(stage.Code, "view.lifecycleTrackers.stages.code"); Require(stage.Label, "view.lifecycleTrackers.stages.label"); }
                }
                EnsureUniqueValues(view.WebComponents.Select(x => x == null ? null : x.Name), "Web Component control", view.Name);
                foreach (var control in view.WebComponents)
                {
                    if (control == null) throw new CliException("View '" + view.Name + "' webComponents cannot contain null entries.");
                    Require(control.Name, "view.webComponents.name");
                    Require(control.ControlType, "view.webComponents.controlType");
                    if (!Regex.IsMatch(control.ControlType, "^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$"))
                        throw new CliException("View '" + view.Name + "' Web Component controlType must be a modern custom-element tag name: " + control.ControlType);
                    if (!control.ReplaceBody)
                        throw new CliException("View '" + view.Name + "' Web Component currently requires replaceBody: true.");
                    if (control.Properties == null) control.Properties = new Dictionary<string, string>();
                    if (control.Properties.Keys.Any(string.IsNullOrWhiteSpace))
                        throw new CliException("View '" + view.Name + "' Web Component properties contains an empty name.");
                    if (control.DataBinding != null)
                    {
                        if(control.DataBinding.LoadOnVisible)
                        {
                            if(control.Events!=null && control.Events.Any(e=>e!=null && e.Name=="LoadRequested"))
                                throw new CliException("LoadRequested is reserved for the deferred list binding.");
                            control.Properties["LoadOnVisible"]="true";
                        }
                        Require(control.DataBinding.Property, "view.webComponents.dataBinding.property");
                        Require(control.DataBinding.Method, "view.webComponents.dataBinding.method");
                        if (!control.DataBinding.ServerUserScoped)
                            throw new CliException("View '" + view.Name + "' Web Component data binding must declare serverUserScoped: true. Browser-supplied identities and unfiltered command projections are not supported.");
                        if (!string.Equals(control.DataBinding.Method, view.DefaultListMethod, StringComparison.OrdinalIgnoreCase))
                            throw new CliException("View '" + view.Name + "' Web Component dataBinding.method must match view.defaultListMethod.");
                        if (!control.Properties.ContainsKey(control.DataBinding.Property))
                            throw new CliException("View '" + view.Name + "' Web Component dataBinding.property must also be declared in properties: " + control.DataBinding.Property);
                    }
                    if (control.Events == null) control.Events = new List<ViewWebComponentEventDefinition>();
                    EnsureUniqueValues(control.Events.Select(x => x == null ? null : x.Name), "Web Component event", view.Name);
                    foreach (var ruleEvent in control.Events)
                    {
                        if (ruleEvent == null) throw new CliException("View '" + view.Name + "' Web Component events cannot contain null entries.");
                        Require(ruleEvent.Name, "view.webComponents.events.name");
                        Require(ruleEvent.Action, "view.webComponents.events.action");
                        Require(ruleEvent.SourceProperty, "view.webComponents.events.sourceProperty");
                        if (!string.Equals(ruleEvent.Action, "navigate", StringComparison.OrdinalIgnoreCase))
                            throw new CliException("View '" + view.Name + "' Web Component event action must be 'navigate'.");
                        if (!control.Properties.ContainsKey(ruleEvent.SourceProperty))
                            throw new CliException("View '" + view.Name + "' Web Component event sourceProperty must also be declared in properties: " + ruleEvent.SourceProperty);
                        if (!string.Equals(ruleEvent.Target, "_self", StringComparison.OrdinalIgnoreCase) &&
                            !string.Equals(ruleEvent.Target, "_blank", StringComparison.OrdinalIgnoreCase))
                            throw new CliException("View '" + view.Name + "' Web Component navigate target must be _self or _blank.");
                    }
                }
                if (view.WebComponents.Count > 1)
                    throw new CliException("View '" + view.Name + "' currently supports one full-body Web Component.");
                if (view.WebComponents.Count > 0 && view.Type != "capture")
                    throw new CliException("View '" + view.Name + "' Web Component placement requires type 'capture'.");
                if (view.WebComponents.Count > 0 &&
                    (view.CommandPanel!=null || view.Charts.Count > 0 || view.MetricCards.Count > 0 || view.LifecycleTrackers.Count > 0 ||
                     view.Sections.Count > 0 || view.Help.Count > 0))
                    throw new CliException("View '" + view.Name + "' full-body Web Component cannot be combined with native presentation transformers.");
                foreach (var control in view.WebComponents)
                {
                    string tagName;
                    if (!control.Properties.TryGetValue("TagName", out tagName) ||
                        !string.Equals(tagName, control.ControlType, StringComparison.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' Web Component properties.TagName must match controlType.");
                    foreach (var resourceProperty in new[] { "RuntimeScriptFileNames", "DesigntimeScriptFileNames" })
                    {
                        string resources;
                        if (!control.Properties.TryGetValue(resourceProperty, out resources) || string.IsNullOrWhiteSpace(resources))
                            throw new CliException("View '" + view.Name + "' Web Component requires properties." + resourceProperty + ".");
                    }
                }
                if (view.LayoutColumns != 2 && view.LayoutColumns != 4)
                    throw new CliException("View '" + view.Name + "' layoutColumns must be 2 or 4.");
                if (view.LayoutColumns == 4 && view.Type != "capture")
                    throw new CliException("View '" + view.Name + "' can use layoutColumns=4 only for capture/item views.");
                if (!view.Responsive && view.Type == "capture")
                    throw new CliException("View '" + view.Name + "' disables responsive table behavior. Capture Views must remain responsive; use layoutColumns=2 for narrow layouts.");
                foreach (var property in view.ReadOnlyProperties)
                    if (!view.Properties.Contains(property, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' readOnlyProperties entry is not selected in view.properties: " + property);
                ViewPresentationDefinition.CheckHiddenProperties(view);
                foreach (var property in view.HiddenProperties)
                    if (!view.Properties.Contains(property, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' hiddenProperties entry is not selected in view.properties: " + property);
                foreach (var property in view.SingleLineProperties.Concat(view.RequiredProperties).Concat(view.LookupRequiredProperties)
                    .Concat(view.Validations.Select(x => x.Property)))
                    if (!view.Properties.Contains(property, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' field contract references a property not selected in view.properties: " + property);
                foreach (var property in view.RequiredProperties)
                    if (view.HiddenProperties.Contains(property, StringComparer.OrdinalIgnoreCase) ||
                        view.ReadOnlyProperties.Contains(property, StringComparer.OrdinalIgnoreCase) ||
                        view.DefaultValues.Keys.Contains(property, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' requiredProperties must be visible, editable, user-supplied fields: " + property);
                foreach (var validation in view.Validations)
                    if (view.HiddenProperties.Contains(validation.Property, StringComparer.OrdinalIgnoreCase) ||
                        view.ReadOnlyProperties.Contains(validation.Property, StringComparer.OrdinalIgnoreCase) ||
                        view.DefaultValues.Keys.Contains(validation.Property, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' validations must target visible, editable, user-supplied fields: " + validation.Property);
                EnsureUniqueValues(view.Sections.Select(x => x == null ? null : x.Title), "section title", view.Name);
                if (view.Sections.Count > 0)
                {
                    if (view.Type != "capture") throw new CliException("View '" + view.Name + "' sections are supported only on capture/item Views.");
                    var sectionProperties = new List<string>();
                    foreach (var section in view.Sections)
                    {
                        if (section == null) throw new CliException("View '" + view.Name + "' sections cannot contain null entries.");
                        Require(section.Title, "view.sections.title");
                        if (section.Properties == null || section.Properties.Count == 0) throw new CliException("View '" + view.Name + "' section '" + section.Title + "' must contain properties.");
                        sectionProperties.AddRange(section.Properties);
                    }
                    EnsureUniqueValues(sectionProperties, "section property", view.Name);
                    var visible = view.Properties.Where(x => !view.HiddenProperties.Contains(x, StringComparer.OrdinalIgnoreCase)).ToList();
                    if (!sectionProperties.SequenceEqual(visible, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' sections must contain every visible property exactly once and in view.properties order.");
                }
                EnsureUniqueValues(view.Help.Select(x => x == null ? null : x.Property), "help property", view.Name);
                foreach (var help in view.Help)
                {
                    if (help == null) throw new CliException("View '" + view.Name + "' help cannot contain null entries.");
                    if (view.Type != "capture") throw new CliException("View '" + view.Name + "' help is supported only on capture/item Views.");
                    Require(help.Property, "view.help.property");
                    Require(help.Body, "view.help.body");
                    if (!view.Properties.Contains(help.Property, StringComparer.OrdinalIgnoreCase) ||
                        view.HiddenProperties.Contains(help.Property, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' help property must be selected and visible: " + help.Property);
                    if (string.IsNullOrWhiteSpace(help.LinkText)) help.LinkText = "More info";
                    if (string.IsNullOrWhiteSpace(help.Title)) help.Title = view.PropertyLabels.ContainsKey(help.Property) ? view.PropertyLabels[help.Property] : help.Property;
                }
                if (view.SingleLineProperties.Count > 0 && view.Type != "capture")
                    throw new CliException("View '" + view.Name + "' singleLineProperties are supported only on capture/item Views.");
                foreach (var label in view.PropertyLabels)
                {
                    if (!view.Properties.Contains(label.Key, StringComparer.OrdinalIgnoreCase)) throw new CliException("View '" + view.Name + "' propertyLabels entry is not selected in view.properties: " + label.Key);
                    if (string.IsNullOrWhiteSpace(label.Value)) throw new CliException("View '" + view.Name + "' propertyLabels value is empty for property '" + label.Key + "'.");
                }
                foreach (var value in view.DefaultValues)
                {
                    if (string.IsNullOrWhiteSpace(value.Key))
                        throw new CliException("View '" + view.Name + "' defaultValues contains an empty property name.");
                    if (!view.Properties.Contains(value.Key, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' defaultValues entry is not selected in view.properties: " + value.Key);
                    if (value.Value == null)
                        throw new CliException("View '" + view.Name + "' defaultValues must use an explicit string value for property '" + value.Key + "'.");
                }
                if (view.DefaultValues.Count > 0 && view.Type != "capture" && view.Type != "capture-list")
                    throw new CliException("View '" + view.Name + "' defaultValues are supported only on capture or capture-list views.");
                if ((view.Type == "list" || view.Type == "content") && string.IsNullOrWhiteSpace(view.DefaultListMethod))
                    view.DefaultListMethod = "List";
                ListSearchRules.ValidateManifest(view);
                ListSettings.Validate(view);
                view.Area = NormalizeArea(view.Area, "view", view.Name);
                EnsureUniqueValues(view.LookupControls.Select(x => x == null ? null : x.Property), "lookup control property", view.Name);
                foreach (var control in view.LookupControls)
                {
                    if (control == null) throw new CliException("View '" + view.Name + "' lookupControls cannot contain null entries.");
                    Require(control.Lookup, "view.lookupControls.lookup");
                    if (!lookupNames.Contains(control.Lookup))
                        throw new CliException("View '" + view.Name + "' references undeclared lookup '" + control.Lookup + "'.");
                    if (!view.Properties.Contains(control.Property, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("View '" + view.Name + "' lookup property is not selected in view.properties: " + control.Property);
                    if (view.Type != "capture" && view.Type != "capture-list")
                        throw new CliException("Lookup controls are supported only on capture or capture-list views: " + view.Name);
                    if (control.Cascade != null)
                    {
                        Require(control.Cascade.ParentProperty, "view.lookupControls.cascade.parentProperty");
                        Require(control.Cascade.ParentJoinProperty, "view.lookupControls.cascade.parentJoinProperty");
                        Require(control.Cascade.ChildJoinProperty, "view.lookupControls.cascade.childJoinProperty");
                        if (string.Equals(control.Property, control.Cascade.ParentProperty, StringComparison.OrdinalIgnoreCase))
                            throw new CliException("View '" + view.Name + "' cascading lookup cannot use itself as its parent: " + control.Property);
                        if (!view.Properties.Contains(control.Cascade.ParentProperty, StringComparer.OrdinalIgnoreCase))
                            throw new CliException("View '" + view.Name + "' cascading lookup parent is not selected in view.properties: " + control.Cascade.ParentProperty);
                    }
                }
                var lookupProperties = new HashSet<string>(view.LookupControls.Select(x => x.Property), StringComparer.OrdinalIgnoreCase);
                foreach(var binding in view.LookupControls)
                {
                    var seen=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    var cursor=binding;
                    while(cursor.Cascade!=null)
                    {
                        if(!seen.Add(cursor.Property))
                            throw new CliException("Cyclic lookup chain in "+view.Name+" at "+cursor.Property);
                        var parent=cursor.Cascade.ParentProperty;
                        cursor=view.LookupControls.SingleOrDefault(x=>String.Equals(x.Property,parent,StringComparison.OrdinalIgnoreCase));
                        if(cursor==null)throw new CliException("Missing parent lookup "+parent+" in "+view.Name);
                        if(binding.Cascade.PendingText!=null &&
                            (!binding.Cascade.ReloadOnChange || string.IsNullOrWhiteSpace(binding.Cascade.PendingText)))
                            throw new CliException("pendingText requires a reloading lookup in "+view.Name);
                    }
                }
                var missingLookups = view.LookupRequiredProperties.Where(x => !lookupProperties.Contains(x)).ToList();
                if (missingLookups.Count > 0)
                    throw new CliException("View '" + view.Name + "' requires declared lookupControls for controlled properties: " + string.Join(", ", missingLookups.ToArray()) + ".");
                var ungovernedCountries = FindUngovernedCountryReferences(view);
                if (ungovernedCountries.Count > 0)
                    throw new CliException("View '" + view.Name +
                        "' must declare lookupControls and lookupRequiredProperties for editable country references: " +
                        string.Join(", ", ungovernedCountries.ToArray()) + ".");
                var defaultedLookups = view.DefaultValues.Keys.Where(lookupProperties.Contains).ToList();
                if (defaultedLookups.Count > 0)
                    throw new CliException("View '" + view.Name + "' defaultValues cannot initialize lookup controls: " + string.Join(", ", defaultedLookups.ToArray()) + ". Keep the lookup editable; declarative default selection is not supported.");
                viewNames.Add(view.Name);
            });

            var incomplete=failures.Count!=0;
            ValidateManifestItems(Application.Forms,"application.forms",failures,form=>
            {
                if (form == null) throw new CliException("application.forms cannot contain null entries.");
                // Even if an unrelated View failed, check rules on Forms with all their dependencies.
                if(incomplete && (form.Views==null || form.Views.Any(n=>!viewNames.Contains(n)) ||
                    form.Tabs==null || form.Tabs.Any(t=>t==null || t.Views==null || t.Views.Any(n=>!viewNames.Contains(n)))))return;
                FormPreFillRules.CheckConnections(form, Application.Views);
                RuntimeState.CheckRoles(Application);
                RuntimeState.CheckCommands(form,Application.Views,Application.Forms);
                if(incomplete)return;
                if(form.QuoteBasket!=null){
                    var basket=form.QuoteBasket;
                    var required=new[]{basket.Editor,basket.Lines,basket.Summary};
                    if(form.Views==null || required.Distinct().Count()!=3 || required.Except(form.Views).Any() ||
                       !Application.Views.Any(x=>x.Name==basket.Summary && x.QuoteSummary) ||
                       !Application.Views.Any(x=>x.Name==basket.Lines && x.Type=="list") ||
                       !Application.Views.Any(x=>x.Name==basket.Editor && x.Type=="capture" &&
                         !new[]{"FamilyCode","ItemCode","VariantCode","Units","DeliverySite","DeliveryNote","Justification"}.Except(x.Properties).Any()))
                        throw new CliException("Quote basket requires distinct editor, lines and summary Views.");
                }
                FormPreFillRules.ValidateNavigation(form, Application.Forms, Verification == null ? null : Verification.RuntimeBaseUrl);
                if (form.Views == null) form.Views = new List<string>();
                if (form.Options == null) form.Options = new List<string>();
                if (form.Behaviors == null) form.Behaviors = new List<string>();
                if (form.Tabs == null) form.Tabs = new List<FormTabDefinition>();
                if (form.ListClickTabNavigation == null) form.ListClickTabNavigation = new List<ListClickTabNavigationDefinition>();
                if (form.HiddenVariables == null) form.HiddenVariables = new List<HiddenVariableDefinition>();
                EnsureUniqueValues(form.HiddenVariables.Select(x => x == null ? null : x.Name), "hidden variable", form.Name);
                foreach(var field in form.HiddenVariables)
                    if(field==null||string.IsNullOrWhiteSpace(field.Name)||string.IsNullOrWhiteSpace(field.DataType))
                        throw new CliException("Form diagnostic fields require name and dataType.");
                if (form.MasterDetail != null && form.MasterDetail.Details == null) form.MasterDetail.Details = new List<MasterDetailChildDefinition>();
                if (form.GuidedJourney != null && form.GuidedJourney.Steps == null) form.GuidedJourney.Steps = new List<GuidedJourneyStepDefinition>();
                if (form.ViewTitles == null) form.ViewTitles = new Dictionary<string, string>();
                if (form.UntitledViews == null) form.UntitledViews = new Dictionary<string, string>();
                if (form.PreFill == null) form.PreFill = new FormPreFillDefinition();
                RequireArtifactName(form.Name, "form.name");
                RejectVersionToken(form.Name, "form.name");
                if (form.UseStyleProfile == true && string.IsNullOrWhiteSpace(Application.StyleProfile))
                    throw new CliException("Form '" + form.Name + "' sets useStyleProfile=true but application.styleProfile is not selected.");
                if (form.UseCommonHeader == true && Application.CommonHeader != null && !Application.CommonHeader.Enabled)
                    throw new CliException("Form '" + form.Name + "' sets useCommonHeader=true but application.commonHeader is disabled.");
                if (form.UseCommonFooter == true && form.UseCommonHeader == false)
                    throw new CliException("Form '" + form.Name + "' cannot set useCommonFooter=true while useCommonHeader=false.");
                if (form.UseCommonFooter == true && Application.CommonHeader != null &&
                    Application.CommonHeader.Enabled && !string.IsNullOrWhiteSpace(Application.CommonHeader.View) &&
                    Application.CommonHeader.Footer == null)
                    throw new CliException("Form '" + form.Name + "' sets useCommonFooter=true but application.commonHeader has no footer.");
                if (form.Views.Count == 0) throw new CliException("Form '" + form.Name + "' must reference at least one view.");
                EnsureUniqueValues(form.Views, "view reference", form.Name);
                ViewInstanceSettings.Validate(form);
                foreach (var viewName in form.Views)
                    if (!viewNames.Contains(viewName)) throw new CliException("Form '" + form.Name + "' references undeclared view '" + viewName + "'.");
                foreach (var item in form.ViewTitles)
                {
                    if (!form.Views.Contains(item.Key, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("Form '" + form.Name + "' declares a title for a view not present on the form: " + item.Key);
                    if (string.IsNullOrWhiteSpace(item.Value))
                        throw new CliException("Form '" + form.Name + "' viewTitles values must be non-empty. Use untitledViews with a reason to suppress a title: " + item.Key);
                }
                foreach (var item in form.UntitledViews)
                {
                    if (!form.Views.Contains(item.Key, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("Form '" + form.Name + "' declares an untitled exception for a view not present on the form: " + item.Key);
                    if (string.IsNullOrWhiteSpace(item.Value))
                        throw new CliException("Form '" + form.Name + "' untitledViews must explain why the title is suppressed: " + item.Key);
                    if (form.ViewTitles.Keys.Contains(item.Key, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("Form '" + form.Name + "' cannot both title and suppress the same view: " + item.Key);
                }
                ValidateValues(form.Options, AllowedFormOptions, "form option", form.Name);
                ValidateValues(form.Behaviors, AllowedFormBehaviors, "form behavior", form.Name);
                form.Area = NormalizeArea(form.Area, "form", form.Name);
                ValidateTabs(form);
                ValidateWorkflowStartButton(form);
                ValidateCompletionButton(form);
                ValidatePreFill(form);
                ValidateListClickTabNavigation(form, Application.Views);
                ValidateListClickRules(form, Application.Views);
                ValidateMasterDetail(form, Application.Views);
                ValidateGuidedJourney(form);
            });
            if(failures.Count!=0)throw new CliException(String.Join(Environment.NewLine+"- ",failures));
            ValidateLinkValues(Application);
            ApplyPanelFlags(Application);
            ValidateRequiredSources(Application);
            ValidateProcessNames(Application);
            SubformEditor.Validate(Application);

            foreach (var view in Application.Views.Where(x => x.CommandPanel != null))
                foreach (var control in RuntimeState.PanelControls(view).Where(x => x.Lookup != null))
                    if (!lookupNames.Contains(control.Lookup))
                        throw new CliException("View '" + view.Name + "' control " + control.Name + " uses lookup '" + control.Lookup + "'. Declare it in application.lookups: {\"name\":\"" + control.Lookup + "\",\"smartObject\":...,\"method\":\"GetList\",\"valueProperty\":...,\"displayProperty\":...}.");
            foreach (var lookup in Application.Lookups.Where(x => !string.IsNullOrWhiteSpace(x.AdminForm)))
            {
                var form = Application.Forms.SingleOrDefault(x => string.Equals(x.Name, lookup.AdminForm, StringComparison.OrdinalIgnoreCase));
                if (form == null) throw new CliException("Lookup '" + lookup.Name + "' adminForm is not declared: " + lookup.AdminForm);
                if (!string.Equals(form.Area, "admin", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Lookup '" + lookup.Name + "' adminForm must use area 'admin': " + lookup.AdminForm);
                var adminViews = Application.Views.Where(x => form.Views.Contains(x.Name, StringComparer.OrdinalIgnoreCase) && string.Equals(x.SmartObject, lookup.SmartObject, StringComparison.OrdinalIgnoreCase)).ToList();
                if (!adminViews.Any(x => (x.Type == "capture" || x.Type == "capture-list") &&
                    (x.Options.Contains("all-methods", StringComparer.OrdinalIgnoreCase) ||
                     (new[] { "Create", "Delete" }.All(m => x.Methods.Contains(m, StringComparer.OrdinalIgnoreCase)) &&
                      new[] { "Update", "Save" }.Any(m => x.Methods.Contains(m, StringComparer.OrdinalIgnoreCase))))))
                    throw new CliException("Lookup '" + lookup.Name + "' adminForm must contain a CRUD capture view over " + lookup.SmartObject + ".");
                if (!adminViews.Any(x => x.Type == "capture-list" || ((x.Type == "list" || x.Type == "content") && !string.IsNullOrWhiteSpace(x.DefaultListMethod))))
                    throw new CliException("Lookup '" + lookup.Name + "' adminForm must contain a List view over " + lookup.SmartObject + ".");
            }

            if (Verification.ExpectedViews.Count == 0)
                Verification.ExpectedViews.AddRange(Application.Views.Select(x => x.Name));
            foreach (var search in Application.Views.Where(v => v.ListSearch != null))
                if (!Verification.ExpectedViews.Contains(search.Name, StringComparer.OrdinalIgnoreCase))
                    Verification.ExpectedViews.Add(search.Name);
            if (Verification.ExpectedForms.Count == 0)
                Verification.ExpectedForms.AddRange(Application.Forms.Select(x => x.Name));

            Uri runtimeBase;
            if (Verification.SmokeTestRuntime &&
                (!Uri.TryCreate(Verification.RuntimeBaseUrl, UriKind.Absolute, out runtimeBase) ||
                 (runtimeBase.Scheme != Uri.UriSchemeHttp && runtimeBase.Scheme != Uri.UriSchemeHttps)))
                throw new CliException("verification.runtimeBaseUrl must be an absolute HTTP or HTTPS URL.");
        }

        private static readonly HashSet<string> AllowedViewTypes = NewSet(ViewDefinition.Kinds.Split('|'));
        private static readonly HashSet<string> AllowedViewOptions = NewSet(ViewDefinition.Flags.Split('|'));
        private static readonly HashSet<string> AllowedFormOptions = NewSet(FormDefinition.Flags.Split('|'));
        private static readonly HashSet<string> AllowedFormBehaviors = NewSet(FormDefinition.BehaviorKinds.Split('|'));
        private static readonly HashSet<string> AllowedAreas = NewSet("application", "admin");
        private static readonly HashSet<string> AllowedWorklistActions = NewSet("viewWorkflow", "sleep", "redirect", "release", "share");
        private static readonly HashSet<string> AllowedChartTypes = NewSet(ViewChartDefinition.Types.Split('|'));
        private static readonly HashSet<string> AllowedMetricTones = NewSet("neutral", "positive", "warning", "critical", "info");

        private static void ValidateMasterDetail(FormDefinition form, IEnumerable<ViewDefinition> views)
        {
            var relationship = form.MasterDetail;
            if (relationship == null) return;
            Require(relationship.MasterView, "form.masterDetail.masterView");
            Require(relationship.MasterKeyProperty, "form.masterDetail.masterKeyProperty");
            Require(relationship.MasterCreateMethod, "form.masterDetail.masterCreateMethod");
            Require(relationship.MasterUpdateMethod, "form.masterDetail.masterUpdateMethod");
            Require(relationship.MasterReadMethod, "form.masterDetail.masterReadMethod");
            Require(relationship.SaveButtonText, "form.masterDetail.saveButtonText");
            Require(relationship.SuccessMessageTitle, "form.masterDetail.successMessageTitle");
            Require(relationship.SuccessMessageBody, "form.masterDetail.successMessageBody");
            if (!form.Views.Contains(relationship.MasterView, StringComparer.OrdinalIgnoreCase))
                throw new CliException("Form '" + form.Name + "' masterDetail.masterView is not present on the form: " + relationship.MasterView);
            var master = views.Single(x => string.Equals(x.Name, relationship.MasterView, StringComparison.OrdinalIgnoreCase));
            if (master.Type != "capture") throw new CliException("Form '" + form.Name + "' master-detail master must be a capture/item view: " + master.Name);
            if (!master.Properties.Contains(relationship.MasterKeyProperty, StringComparer.OrdinalIgnoreCase))
                throw new CliException("Form '" + form.Name + "' master view must select the generated key property so it can be returned by Create: " + relationship.MasterKeyProperty);
            foreach (var method in new[] { relationship.MasterCreateMethod, relationship.MasterUpdateMethod, relationship.MasterReadMethod })
                if (!master.Methods.Contains(method, StringComparer.OrdinalIgnoreCase) && !master.Options.Contains("all-methods", StringComparer.OrdinalIgnoreCase))
                    throw new CliException("Form '" + form.Name + "' master view does not select required master-detail method '" + method + "'.");
            if (relationship.Details.Count == 0) throw new CliException("Form '" + form.Name + "' masterDetail.details must contain at least one child view.");
            EnsureUniqueValues(relationship.Details.Select(x => x == null ? null : x.View), "master-detail child view", form.Name);
            foreach (var child in relationship.Details)
            {
                if (child == null) throw new CliException("Form '" + form.Name + "' masterDetail.details cannot contain null entries.");
                Require(child.ForeignKeyProperty, "form.masterDetail.details.foreignKeyProperty");
                Require(child.CreateMethod, "form.masterDetail.details.createMethod");
                Require(child.UpdateMethod, "form.masterDetail.details.updateMethod");
                Require(child.DeleteMethod, "form.masterDetail.details.deleteMethod");
                Require(child.ListMethod, "form.masterDetail.details.listMethod");
                if (!form.Views.Contains(child.View, StringComparer.OrdinalIgnoreCase))
                    throw new CliException("Form '" + form.Name + "' master-detail child view is not present on the form: " + child.View);
                var detail = views.Single(x => string.Equals(x.Name, child.View, StringComparison.OrdinalIgnoreCase));
                if (detail.Type != "capture-list" || !detail.Options.Contains("editable", StringComparer.OrdinalIgnoreCase))
                    throw new CliException("Form '" + form.Name + "' master-detail child must be an editable capture-list view: " + detail.Name);
                foreach (var method in new[] { child.CreateMethod, child.UpdateMethod, child.DeleteMethod, child.ListMethod })
                    if (!detail.Methods.Contains(method, StringComparer.OrdinalIgnoreCase) && !detail.Options.Contains("all-methods", StringComparer.OrdinalIgnoreCase) &&
                        !string.Equals(detail.DefaultListMethod, method, StringComparison.OrdinalIgnoreCase))
                        throw new CliException("Form '" + form.Name + "' detail view '" + detail.Name + "' does not select required method '" + method + "'.");
            }
            if (relationship.Review != null)
            {
                Require(relationship.Review.View, "form.masterDetail.review.view");
                Require(relationship.Review.KeyProperty, "form.masterDetail.review.keyProperty");
                Require(relationship.Review.ReadMethod, "form.masterDetail.review.readMethod");
                Require(relationship.Review.Tab, "form.masterDetail.review.tab");
                if (!form.Views.Contains(relationship.Review.View, StringComparer.OrdinalIgnoreCase)) throw new CliException("Form '" + form.Name + "' master-detail review View is not present on the form: " + relationship.Review.View);
                var review = views.Single(x => string.Equals(x.Name, relationship.Review.View, StringComparison.OrdinalIgnoreCase));
                if (review.Type != "capture") throw new CliException("Form '" + form.Name + "' review must be a capture/item View: " + review.Name);
                if (!review.Properties.Contains(relationship.Review.KeyProperty, StringComparer.OrdinalIgnoreCase)) throw new CliException("Form '" + form.Name + "' review View must select its key property: " + relationship.Review.KeyProperty);
                if (!review.Methods.Contains(relationship.Review.ReadMethod, StringComparer.OrdinalIgnoreCase) && !review.Options.Contains("all-methods", StringComparer.OrdinalIgnoreCase)) throw new CliException("Form '" + form.Name + "' review View does not select Read method '" + relationship.Review.ReadMethod + "'.");
                var reviewTab = form.Tabs.FirstOrDefault(x => string.Equals(x.Name, relationship.Review.Tab, StringComparison.OrdinalIgnoreCase));
                if (reviewTab == null || !reviewTab.Views.Contains(relationship.Review.View, StringComparer.OrdinalIgnoreCase)) throw new CliException("Form '" + form.Name + "' review View must be placed on review tab '" + relationship.Review.Tab + "'.");
            }
        }

        private static void ValidateWorkflowStartButton(FormDefinition form)
        {
            var button = form.WorkflowStartButton;
            if (button == null) return;
            RequireArtifactName(button.Name, "form.workflowStartButton.name");
            Require(button.Text, "form.workflowStartButton.text");
            RequireArtifactName(button.Tab, "form.workflowStartButton.tab");
            if (form.Tabs.Count == 0)
                throw new CliException("Form '" + form.Name + "' workflowStartButton requires a tabbed form.");
            if (!form.Tabs.Any(x => string.Equals(x.Name, button.Tab, StringComparison.OrdinalIgnoreCase)))
                throw new CliException("Form '" + form.Name + "' workflowStartButton references undeclared tab '" + button.Tab + "'.");
        }

        private static void ValidateCompletionButton(FormDefinition form)
        {
            var button = form.CompletionButton;
            if (button == null) return;
            RequireArtifactName(button.Name, "form.completionButton.name");
            Require(button.Text, "form.completionButton.text");
            RequireArtifactName(button.Tab, "form.completionButton.tab");
            Require(button.MessageTitle, "form.completionButton.messageTitle");
            Require(button.MessageBody, "form.completionButton.messageBody");
            if (form.GuidedJourney == null)
                throw new CliException("Form '" + form.Name + "' completionButton is supported only with guidedJourney.");
            if (form.Tabs.Count == 0)
                throw new CliException("Form '" + form.Name + "' completionButton requires a tabbed form.");
            if (!form.Tabs.Any(x => string.Equals(x.Name, button.Tab, StringComparison.OrdinalIgnoreCase)))
                throw new CliException("Form '" + form.Name + "' completionButton references undeclared tab '" + button.Tab + "'.");
            if (new[] { button.Text, button.MessageTitle }.Any(x =>
                x.IndexOf("submit", StringComparison.OrdinalIgnoreCase) >= 0 ||
                x.IndexOf("received", StringComparison.OrdinalIgnoreCase) >= 0) ||
                button.MessageBody.IndexOf("received", StringComparison.OrdinalIgnoreCase) >= 0)
                throw new CliException("Form '" + form.Name + "' completionButton must describe saved-draft completion, not submission or receipt.");
            if (!Regex.IsMatch(button.MessageBody, @"\bnot\s+(?:been\s+)?submitted\b", RegexOptions.IgnoreCase))
                throw new CliException("Form '" + form.Name +
                    "' completionButton.messageBody must explicitly state that the draft has not been submitted.");
        }

        private static void ValidateGuidedJourney(FormDefinition form)
        {
            var journey = form.GuidedJourney;
            if (journey == null) return;
            Require(journey.Title, "form.guidedJourney.title");
            Require(journey.Description, "form.guidedJourney.description");
            Require(journey.BackButtonText, "form.guidedJourney.backButtonText");
            Require(journey.ContinueButtonText, "form.guidedJourney.continueButtonText");
            if (form.MasterDetail == null || form.MasterDetail.Review == null)
                throw new CliException("Form '" + form.Name + "' guidedJourney requires masterDetail.review so Save can persist before Review.");
            if ((form.WorkflowStartButton == null) == (form.CompletionButton == null))
                throw new CliException("Form '" + form.Name +
                    "' guidedJourney requires exactly one final action: workflowStartButton for real submission or completionButton for workflow-free saved-draft completion.");
            if (form.Tabs.Any(x => x.Worklist != null))
                throw new CliException("Form '" + form.Name + "' guidedJourney cannot contain a Worklist tab.");
            if (journey.Steps.Count < 3 || journey.Steps.Count > 7)
                throw new CliException("Form '" + form.Name + "' guidedJourney must contain between 3 and 7 steps.");
            if (journey.Steps.Count != form.Tabs.Count)
                throw new CliException("Form '" + form.Name + "' guidedJourney must map every Form tab exactly once and in the same order.");

            EnsureUniqueValues(journey.Steps.Select(x => x == null ? null : x.Code), "guided journey step code", form.Name);
            EnsureUniqueValues(journey.Steps.Select(x => x == null ? null : x.Label), "guided journey step label", form.Name);
            EnsureUniqueValues(journey.Steps.Select(x => x == null ? null : x.Tab), "guided journey step tab", form.Name);
            for (var index = 0; index < journey.Steps.Count; index++)
            {
                var step = journey.Steps[index];
                if (step == null) throw new CliException("Form '" + form.Name + "' guidedJourney.steps cannot contain null entries.");
                RequireArtifactName(step.Code, "form.guidedJourney.steps.code");
                Require(step.Label, "form.guidedJourney.steps.label");
                Require(step.Description, "form.guidedJourney.steps.description");
                RequireArtifactName(step.Tab, "form.guidedJourney.steps.tab");
                var tab = form.Tabs[index];
                if (!string.Equals(step.Tab, tab.Name, StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Form '" + form.Name + "' guidedJourney step " + (index + 1) +
                        " maps tab '" + step.Tab + "', expected '" + tab.Name + "' from Form tab order.");
                var expectedAdvance = index == journey.Steps.Count - 1
                    ? (form.WorkflowStartButton != null ? "submit" : "complete") :
                    index == journey.Steps.Count - 2 ? "save" : "continue";
                if (!string.Equals(step.Advance, expectedAdvance, StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Form '" + form.Name + "' guidedJourney step '" + step.Code +
                        "' must use advance='" + expectedAdvance + "'.");
            }
            var saveStep = journey.Steps[journey.Steps.Count - 2];
            var finalStep = journey.Steps[journey.Steps.Count - 1];
            var saveTab = form.Tabs.Single(x => string.Equals(x.Name, saveStep.Tab, StringComparison.OrdinalIgnoreCase));
            var finalDetail = form.MasterDetail.Details.Last();
            if (!saveTab.Views.Contains(finalDetail.View, StringComparer.OrdinalIgnoreCase))
                throw new CliException("Form '" + form.Name + "' guidedJourney Save step must contain the final master-detail child View '" +
                    finalDetail.View + "' so the generated Save action is on that screen.");
            if (!string.Equals(form.MasterDetail.Review.Tab, finalStep.Tab, StringComparison.OrdinalIgnoreCase))
                throw new CliException("Form '" + form.Name + "' guidedJourney final step must be masterDetail.review.tab.");
            var finalButtonTab = form.WorkflowStartButton != null
                ? form.WorkflowStartButton.Tab
                : form.CompletionButton.Tab;
            if (!string.Equals(finalButtonTab, finalStep.Tab, StringComparison.OrdinalIgnoreCase))
                throw new CliException("Form '" + form.Name + "' guidedJourney final step must contain its configured final action.");
            if (string.Equals(saveStep.Tab, finalStep.Tab, StringComparison.OrdinalIgnoreCase))
                throw new CliException("Form '" + form.Name + "' guidedJourney Save and final steps must be distinct.");
        }

        private static void ValidatePreFill(FormDefinition form)
        {
            if (!form.PreFill.EffectiveEnabled && string.IsNullOrWhiteSpace(form.PreFill.DisabledReason))
                throw new CliException("Form '" + form.Name +
                    "' preFill.disabledReason is required when the test-only Pre-fill button is disabled.");
            if (form.PreFill.EffectiveEnabled && !string.IsNullOrWhiteSpace(form.PreFill.DisabledReason))
                throw new CliException("Form '" + form.Name +
                    "' preFill.disabledReason is valid only when preFill.enabled is false.");
        }

        private static void ValidateTabs(FormDefinition form)
        {
            if (form.Tabs.Count == 0) return;
            if (form.Options.Contains("no-tabs", StringComparer.OrdinalIgnoreCase))
                throw new CliException("Form '" + form.Name + "' cannot combine tabs with the no-tabs option.");
            if (form.Tabs.Count < 2)
                throw new CliException("Form '" + form.Name + "' must declare at least two tabs when form.tabs is used.");

            EnsureUniqueValues(form.Tabs.Select(x => x == null ? null : x.Name), "tab name", form.Name);
            var placedViews = new List<string>();
            var worklistCount = 0;
            foreach (var tab in form.Tabs)
            {
                if (tab == null) throw new CliException("Form '" + form.Name + "' tabs cannot contain null entries.");
                if (tab.Views == null) tab.Views = new List<string>();
                RequireArtifactName(tab.Name, "form.tabs.name");
                RejectVersionToken(tab.Name, "form.tabs.name");
                EnsureUniqueValues(tab.Views, "tab view reference", form.Name + " / " + tab.Name);
                var hasViews = tab.Views.Count > 0;
                var hasWorklist = tab.Worklist != null;
                if (hasViews == hasWorklist)
                    throw new CliException("Form '" + form.Name + "' tab '" + tab.Name + "' must contain either views or one worklist, but not both.");
                foreach (var viewName in tab.Views)
                {
                    if (!form.Views.Contains(viewName, StringComparer.OrdinalIgnoreCase))
                        throw new CliException("Form '" + form.Name + "' tab '" + tab.Name + "' references a view not declared in form.views: " + viewName);
                    placedViews.Add(viewName);
                }
                if (hasWorklist)
                {
                    worklistCount++;
                    var worklist = tab.Worklist;
                    if (worklist.ProcessFolder!=null && !Regex.IsMatch(worklist.ProcessFolder,@"\A[\p{L}\d][\p{L}\d ._\-]{0,120}\z"))
                        throw new CliException("Supply a single workflow folder name.");
                    if (worklist.Rows < 1 || worklist.Rows > 200)
                        throw new CliException("Form '" + form.Name + "' worklist rows must be between 1 and 200.");
                    if (worklist.RefreshIntervalSeconds < 0)
                        throw new CliException("Form '" + form.Name + "' worklist refreshIntervalSeconds cannot be negative.");
                    Require(worklist.Height, "form.tabs.worklist.height");
                    if (worklist.Actions == null) worklist.Actions = new List<string>();
                    EnsureUniqueValues(worklist.Actions, "worklist action", form.Name + " / " + tab.Name);
                    ValidateValues(worklist.Actions, AllowedWorklistActions, "worklist action", form.Name + " / " + tab.Name);
                }
            }
            EnsureUniqueValues(placedViews, "tabbed view placement", form.Name);
            var omitted = form.Views.Where(x => !placedViews.Contains(x, StringComparer.OrdinalIgnoreCase)).ToArray();
            if (omitted.Length > 0)
                throw new CliException("Form '" + form.Name + "' tabs do not place declared view(s): " + string.Join(", ", omitted));
            if (worklistCount > 1)
                throw new CliException("Form '" + form.Name + "' supports at most one Worklist tab.");
        }

        // K2 generates its own click event for a list and an editor of the same object. A rule on that list needs the same event.
        internal static void ValidateListClickRules(FormDefinition form, IEnumerable<ViewDefinition> views)
        {
            if (form.CommandFlow == null || form.CommandFlow.Rules == null ||
                !form.Behaviors.Contains("load-form-list-click", StringComparer.OrdinalIgnoreCase)) return;
            var hosted = views.Where(x => form.Views.Contains(x.Name, StringComparer.OrdinalIgnoreCase)).ToList();
            foreach (var list in hosted.Where(x => string.Equals(x.Type, "list", StringComparison.OrdinalIgnoreCase) && form.CommandFlow.Rules.Any(r => r.Source == x.Name)))
                if (hosted.Any(x => string.Equals(x.Type, "capture", StringComparison.OrdinalIgnoreCase) && x.SmartObject == list.SmartObject))
                    throw new CliException("Form '" + form.Name + "' handles a click on '" + list.Name + "' twice: behavior 'load-form-list-click' and a commandFlow rule. Remove the behavior. To change tab on a click, put showTab on the rule instead of listClickTabNavigation.");
        }

        // A value in the address reaches a commandFlow Form only through ?name. A plain name reads a control, which is still empty.
        // K2 applies a flag only when a rule changes it. The control itself must carry the flag's default.
        internal static void ApplyPanelFlags(ApplicationOptions app)
        {
            var flags = app.Views.SelectMany(v => v.HiddenVariables).ToLookup(h => h.Name, StringComparer.Ordinal);
            Func<string, bool> starts = name => flags[name].Any(h => string.Equals((h.DefaultValue ?? "").Trim(), "true", StringComparison.OrdinalIgnoreCase));
            var flows = app.Forms.Where(f => f.CommandFlow != null && f.CommandFlow.Rules != null).Select(f => f.CommandFlow).ToList();
            var steps = flows.SelectMany(f => f.Rules).Where(r => r.Steps != null).SelectMany(r => r.Steps).Where(s => s != null).ToList();
            var written = new HashSet<string>(flows.Where(f => f.Outputs != null).SelectMany(f => f.Outputs.Values)
                .Concat(steps.Where(s => s.Outputs != null).SelectMany(s => s.Outputs.Values))
                .Concat(flows.SelectMany(f => f.Rules).Where(r => r.Transfers != null).SelectMany(r => r.Transfers)
                    .Concat(steps.Where(s => s.Transfers != null).SelectMany(s => s.Transfers))
                    .Where(t => t.Value != "#" && !string.Equals(t.Value, "#false", StringComparison.OrdinalIgnoreCase)).Select(t => t.Key)), StringComparer.Ordinal);
            foreach (var view in app.Views.Where(v => v.CommandPanel != null))
            {
                // Forms without rules, or with task rules, can set flags in other ways. Judge only Views used by command flows.
                var used = app.Forms.Any(f => f.CommandFlow != null && f.Views.Contains(view.Name));
                foreach (var control in RuntimeState.PanelControls(view))
                {
                    control.StartsVisible = control.VisibleWhen != null && starts(control.VisibleWhen);
                    control.StartsEnabled = control.EnabledWhen != null && starts(control.EnabledWhen);
                    foreach (var flag in new[] { control.VisibleWhen, control.EnabledWhen }.Where(n => n != null))
                        if (used && !starts(flag) && !written.Contains(flag))
                            throw new CliException("View '" + view.Name + "' control " + control.Name + " waits for " + flag + ", but no rule makes " + flag + " true. Nobody can use the control. Set \"" + flag + "\":\"#true\" in the Init transfers, or in the rule after which the control applies.");
                }
            }
        }

        internal static void ValidateLinkValues(ApplicationOptions app)
        {
            foreach (var form in app.Forms.Where(f => f.CommandFlow != null && f.CommandFlow.Rules != null))
                foreach (var rule in form.CommandFlow.Rules.Where(r => r.Navigate != null && r.Query != null))
                {
                    var target = app.Forms.FirstOrDefault(f => string.Equals(f.Name, rule.Navigate, StringComparison.OrdinalIgnoreCase));
                    if (target == null || target.CommandFlow == null) continue;
                    var text = new JavaScriptSerializer().Serialize(target.CommandFlow);
                    foreach (var name in rule.Query.Keys)
                        if (!Regex.IsMatch(text, @"\?" + Regex.Escape(name) + "\"", RegexOptions.IgnoreCase))
                            throw new CliException("Form '" + form.Name + "' sends " + name + " to '" + target.Name + "', but that Form never reads it. Use \"?" + name + "\" as the input value in its Init rule. Without the question mark the name means a control.");
                }
        }

        // A button cannot wait for a value that people cannot type and that no earlier rule supplies.
        internal static void ValidateRequiredSources(ApplicationOptions app)
        {
            foreach (var form in app.Forms.Where(f => f.CommandFlow != null && f.CommandFlow.SmartBox && f.CommandFlow.Rules != null))
            {
                var flow = form.CommandFlow;
                var views = app.Views.Where(v => form.Views.Contains(v.Name, StringComparer.OrdinalIgnoreCase)).ToList();
                var hidden = views.SelectMany(v => v.HiddenVariables ?? new List<HiddenVariableDefinition>()).ToList();
                var shown = new HashSet<string>(views.Where(v => v.CommandPanel != null).SelectMany(RuntimeState.PanelControls)
                    .Where(c => c.ReadOnly || c.Kind == "Label" || c.Kind == "DataLabel").Select(c => c.Name), StringComparer.Ordinal);
                var ready = new HashSet<string>(hidden.Where(h => !string.IsNullOrEmpty(h.DefaultValue)).Select(h => h.Name), StringComparer.Ordinal);
                if (flow.Task) ready.Add("dlbWorkflowWork");
                foreach (var rule in flow.Rules.Where(r => r.Required != null))
                {
                    var filled = new HashSet<string>(ready, StringComparer.Ordinal);
                    foreach (var other in flow.Rules.Where(r => r != rule))
                    {
                        var steps = (other.Steps ?? new List<SmartBoxStep>()).Where(s => s != null).ToList();
                        var moves = steps.Where(s => s.Transfers != null).SelectMany(s => s.Transfers);
                        if (other.Transfers != null) moves = moves.Concat(other.Transfers);
                        filled.UnionWith(moves.Where(t => t.Value != "#").Select(t => t.Key));
                        filled.UnionWith(steps.Where(s => s.Outputs != null).SelectMany(s => s.Outputs.Values));
                        if (other.Current != null) filled.Add(other.Current);
                    }
                    foreach (var name in rule.Required.Where(n => (shown.Contains(n) || hidden.Any(h => h.Name == n)) && !filled.Contains(n)))
                    {
                        string ticket;
                        var launch = rule.Start && flow.Outputs != null && flow.Outputs.TryGetValue("LaunchTicket", out ticket) && ticket == name;
                        throw new CliException("Form '" + form.Name + "' rule " + rule.Source + " requires " + name + ", but people cannot type in it and no other rule fills it. The button would always show its guidance and do nothing. " +
                            (launch ? "LaunchTicket is the key of the saved record, not a value the workflow returns. Point it at the control that holds that key." : "Fill it in Init or in the rule that selects the record, or remove it from required."));
                    }
                }
            }
        }

        // K2 publishes a workflow as folder\name. The solution's own category is not part of that name.
        internal static void ValidateProcessNames(ApplicationOptions app)
        {
            var root = (app.RootCategoryPath ?? "").Split('\\')[0];
            foreach (var form in app.Forms.Where(f => f.CommandFlow != null && !string.IsNullOrWhiteSpace(f.CommandFlow.Process)))
            {
                var parts = form.CommandFlow.Process.Split('\\');
                if (parts.Length > 2 && root.Length > 0 && parts[0].Equals(root, StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Form '" + form.Name + "' commandFlow.process starts with the category " + parts[0] + ", which is not part of the workflow's name. K2 would answer that the process is not found. Use \"" + string.Join("\\\\", parts.Skip(parts.Length - 2)) + "\".");
            }
        }

        private static void ValidateListClickTabNavigation(FormDefinition form, IEnumerable<ViewDefinition> views)
        {
            if (form.ListClickTabNavigation.Count == 0) return;
            if (form.Tabs.Count == 0)
                throw new CliException("Form '" + form.Name + "' listClickTabNavigation requires form.tabs.");
            if (!form.Behaviors.Contains("load-form-list-click", StringComparer.OrdinalIgnoreCase))
                throw new CliException("Form '" + form.Name + "' listClickTabNavigation requires behavior 'load-form-list-click' so the selected item is loaded before the tab changes.");
            EnsureUniqueValues(form.ListClickTabNavigation.Select(x => x == null ? null : x.SourceView), "list-click tab source view", form.Name);
            foreach (var navigation in form.ListClickTabNavigation)
            {
                if (navigation == null) throw new CliException("Form '" + form.Name + "' listClickTabNavigation cannot contain null entries.");
                Require(navigation.SourceView, "form.listClickTabNavigation.sourceView");
                Require(navigation.TargetTab, "form.listClickTabNavigation.targetTab");
                if (!form.Views.Contains(navigation.SourceView, StringComparer.OrdinalIgnoreCase))
                    throw new CliException("Form '" + form.Name + "' listClickTabNavigation references a source view not present on the form: " + navigation.SourceView);
                var sourceView = views.Single(x => string.Equals(x.Name, navigation.SourceView, StringComparison.OrdinalIgnoreCase));
                if (!string.Equals(sourceView.Type, "list", StringComparison.OrdinalIgnoreCase))
                    throw new CliException("Form '" + form.Name + "' listClickTabNavigation source must be a list view: " + navigation.SourceView);
                var sourceTab = form.Tabs.Single(x => x.Views.Contains(navigation.SourceView, StringComparer.OrdinalIgnoreCase));
                var targetTab = form.Tabs.SingleOrDefault(x => string.Equals(x.Name, navigation.TargetTab, StringComparison.OrdinalIgnoreCase));
                if (targetTab == null)
                    throw new CliException("Form '" + form.Name + "' listClickTabNavigation references an unknown target tab: " + navigation.TargetTab);
                if (object.ReferenceEquals(sourceTab, targetTab))
                    throw new CliException("Form '" + form.Name + "' listClickTabNavigation target must differ from the source view's tab: " + navigation.TargetTab);
            }
        }

        private static string NormalizeArea(string value, string kind, string owner)
        {
            var area = string.IsNullOrWhiteSpace(value) ? "application" : value.Trim().ToLowerInvariant();
            if (!AllowedAreas.Contains(area)) throw new CliException("Unsupported " + kind + " area '" + value + "' for " + owner + ".");
            return area;
        }

        private static HashSet<string> NewSet(params string[] values)
        {
            return new HashSet<string>(values, StringComparer.OrdinalIgnoreCase);
        }

        private static void ValidateValues(IEnumerable<string> values, HashSet<string> allowed, string kind, string owner)
        {
            foreach (var value in values)
            {
                if (string.IsNullOrWhiteSpace(value) || !allowed.Contains(value))
                    throw new CliException("Unsupported " + kind + " '" + value + "' for " + owner + ".");
            }
        }

        private static void EnsureUnique(IEnumerable<string> values, string kind)
        {
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var value in values)
            {
                RequireArtifactName(value, kind + ".name");
                if (!seen.Add(value)) throw new CliException("Duplicate " + kind + " name: " + value);
            }
        }

        private static void EnsureUniqueValues(IEnumerable<string> values, string kind, string owner)
        {
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var value in values)
            {
                if (string.IsNullOrWhiteSpace(value)) throw new CliException("Empty " + kind + " in " + owner + ".");
                if (!seen.Add(value)) throw new CliException("Duplicate " + kind + " '" + value + "' in " + owner + ".");
            }
        }

        private static void RequireArtifactName(string value, string field)
        {
            Require(value, field);
            if (value.IndexOfAny(new[] { '\\', '/', ':', '*', '?', '"', '<', '>', '|' }) >= 0)
                throw new CliException("Manifest field '" + field + "' contains unsupported punctuation.");
        }

        private static void ValidateRootCategoryPath(string value)
        {
            var segments = value.Split(new[] { '\\' }, StringSplitOptions.RemoveEmptyEntries);
            if (segments.Length == 0) throw new CliException("application.rootCategoryPath must contain a category name.");
            if (segments.Any(IsVersionSegment))
                throw new CliException("application.rootCategoryPath must not contain version folders. K2 versions artifacts internally.");
            var leaf = segments[segments.Length - 1];
            if (leaf.Equals("Forms", StringComparison.OrdinalIgnoreCase) || leaf.Equals("Views", StringComparison.OrdinalIgnoreCase) || leaf.Equals("Admin", StringComparison.OrdinalIgnoreCase))
                throw new CliException("application.rootCategoryPath must be the application root; the CLI appends Forms, Views, and Admin subcategories.");
        }

        private static bool IsVersionSegment(string value)
        {
            return Regex.IsMatch(value.Trim(), @"^(?:v\d+(?:\.\d+)*|\d+\.\d+(?:\.\d+)*)$", RegexOptions.IgnoreCase);
        }

        private static void RejectVersionToken(string value, string field)
        {
            if (Regex.IsMatch(value, @"(?:^|[\s._-])(?:v\d+(?:\.\d+)*|\d+\.\d+(?:\.\d+)*)(?=$|[\s._-])", RegexOptions.IgnoreCase))
                throw new CliException("Manifest field '" + field + "' must not contain a version token. K2 versions forms and views internally.");
        }

        private static void Require(string value, string field)
        {
            if (string.IsNullOrWhiteSpace(value)) throw new CliException("Manifest field '" + field + "' is required.");
        }

        internal static bool IsCountryReferenceProperty(string property)
        {
            return !string.IsNullOrWhiteSpace(property) &&
                (property.EndsWith("CountryCode", StringComparison.OrdinalIgnoreCase) ||
                 property.EndsWith("CountryId", StringComparison.OrdinalIgnoreCase));
        }

        internal static List<string> FindUngovernedCountryReferences(ViewDefinition view)
        {
            if (view == null || (view.Type != "capture" && view.Type != "capture-list"))
                return new List<string>();
            var lookupProperties = new HashSet<string>(
                (view.LookupControls ?? new List<LookupControlDefinition>())
                    .Where(x => x != null).Select(x => x.Property),
                StringComparer.OrdinalIgnoreCase);
            return (view.Properties ?? new List<string>()).Where(x =>
                IsCountryReferenceProperty(x) &&
                !(view.HiddenProperties ?? new List<string>()).Contains(x, StringComparer.OrdinalIgnoreCase) &&
                !(view.ReadOnlyProperties ?? new List<string>()).Contains(x, StringComparer.OrdinalIgnoreCase) &&
                !(view.DefaultValues ?? new Dictionary<string, string>()).Keys.Contains(x, StringComparer.OrdinalIgnoreCase) &&
                (!lookupProperties.Contains(x) ||
                 !(view.LookupRequiredProperties ?? new List<string>()).Contains(x, StringComparer.OrdinalIgnoreCase)))
                .ToList();
        }
    }

    public sealed class K2ConnectionOptions
    {
        public string Host { get; set; }
        public int Port { get; set; }
        public bool Integrated { get; set; }
        public string SecurityLabel { get; set; }
        public string Domain { get; set; }
        public string UserName { get; set; }
        public string PasswordEnvironmentVariable { get; set; }

        public K2ConnectionOptions()
        {
            Host = "localhost";
            Port = 5555;
            Integrated = true;
            SecurityLabel = "K2";
        }
    }

    public sealed class ApplicationOptions
    {
        [ManifestField(Required=true)] public string RootCategoryPath { get; set; }
        public string CategoryPath { get; set; }
        [ManifestField(Options="server|client")] public string Initialization { get; set; }
        public bool DebugTables { get; set; }
        public string Theme { get; set; }
        public string StyleProfile { get; set; }
        public string SolutionCode { get; set; }
        public CommonHeaderDefinition CommonHeader { get; set; }
        public bool ReplaceExisting { get; set; }
        public bool CheckIn { get; set; }
        [ManifestField(Required=true,Min=1)] public List<ViewDefinition> Views { get; set; }
        [ManifestField(Required=true,Min=1)] public List<FormDefinition> Forms { get; set; }
        public List<LookupSourceDefinition> Lookups { get; set; }
        [ManifestField(Help="Check the caller's role before any Form loads. Then every Form declares allowedRoles.")] public RoleAccess RoleAccess { get; set; }

        [ScriptIgnore]
        public string ViewsCategoryPath { get { return RootCategoryPath.TrimEnd('\\') + "\\Views"; } }

        [ScriptIgnore]
        public string FormsCategoryPath { get { return RootCategoryPath.TrimEnd('\\') + "\\Forms"; } }

        [ScriptIgnore]
        public string AdminViewsCategoryPath { get { return RootCategoryPath.TrimEnd('\\') + "\\Admin\\Views"; } }

        [ScriptIgnore]
        public string AdminFormsCategoryPath { get { return RootCategoryPath.TrimEnd('\\') + "\\Admin\\Forms"; } }

        public string GetViewCategoryPath(ViewDefinition view) { return view.Area == "admin" ? AdminViewsCategoryPath : ViewsCategoryPath; }
        public string GetFormCategoryPath(FormDefinition form) { return form.Area == "admin" ? AdminFormsCategoryPath : FormsCategoryPath; }

        public ApplicationOptions()
        {
            Theme = "Lithium";
            CheckIn = true;
            Views = new List<ViewDefinition>();
            Forms = new List<FormDefinition>();
            Lookups = new List<LookupSourceDefinition>();
        }
    }

    public sealed class CommonHeaderDefinition
    {
        public bool Enabled { get; set; }
        public string Environment { get; set; }
        public string View { get; set; }
        public Guid ViewGuid { get; set; }
        public string Title { get; set; }
        public string InstanceName { get; set; }
        public bool? IsCollapsible { get; set; }
        public string InitializeEvent { get; set; }
        public List<string> ServerRules { get; set; }
        public bool ServerRulesBeforeControlTransfers { get; set; }
        public Dictionary<string, string> Parameters { get; set; }
        public Dictionary<string, string> ServerLoadControlTransfers { get; set; }
        public CommonFooterDefinition Footer { get; set; }
        public string Reason { get; set; }

        public CommonHeaderDefinition()
        {
            Enabled = true;
            ServerRules = new List<string>();
            Parameters = new Dictionary<string, string>();
            ServerLoadControlTransfers = new Dictionary<string, string>();
        }
    }

    public sealed class CommonFooterDefinition
    {
        public string View { get; set; }
        public Guid ViewGuid { get; set; }
        public string Title { get; set; }
    }

    public sealed class ViewDefinition
    {
        internal const string Kinds = "capture|list|content|capture-list";
        internal const string Flags = "display-controls|all-properties|all-methods|labels-left|colon-labels|toolbar|editable";
        public List<string> SelectionOnly { get; set; }
        public List<CalculationDefinition> CalculatedFields { get; set; }
        public List<ConditionalFieldDefinition> ConditionalFields { get; set; }
        public List<GuidanceDefinition> Guidance { get; set; }
        public string ProjectTitle { get; set; }
        [ManifestField(Required=true)] public string Name { get; set; }
        public bool ReuseExisting { get; set; }
        [ManifestField(Required=true)] public string SmartObject { get; set; }
        [ManifestField(Required=true,Options=Kinds,Help="Use capture for a Load panel, list for a read-only grid.")] public string Type { get; set; }
        public List<string> Properties { get; set; }
        [ManifestField(Help="Use [] with capture command panels or Query reports.")] public List<string> Methods { get; set; }
        [ManifestField(Help="Use the declared read method. SmartBox typically uses GetList. Project Queries use List.")] public string DefaultListMethod { get; set; }
        [ManifestField(Help="Generated read-only list loaded by commandFlow. Map it in Init.refresh unless deferred. Filter child rows on open and parent changes.")] public bool FormDrivenList { get; set; }
        [ManifestField(Help="Required Query parameter for a Form-driven List. Use the exact parameter in every refresh. Omit for GetList.")] public string FormListParameter { get; set; }
        public ListSearchDefinition ListSearch { get; set; }
        public ListSettings ListSettings { get; set; }
        [ManifestField(Options=Flags)] public List<string> Options { get; set; }
        public string Area { get; set; }
        public List<LookupControlDefinition> LookupControls { get; set; }
        public List<string> ReadOnlyProperties { get; set; }
        public List<string> HiddenProperties { get; set; }
        public Dictionary<string, string> PropertyLabels { get; set; }
        [ManifestField(Help="Generated property controls only. On a commandPanel, use explicit step inputs instead.")] public Dictionary<string, string> DefaultValues { get; set; }
        public int? LayoutColumns { get; set; }
        public string RecordEditorKey { get; set; }
        public bool SemanticButtons { get; set; }
        public bool Responsive { get; set; }
        public List<string> SingleLineProperties { get; set; }
        public List<string> RequiredProperties { get; set; }
        public List<string> LookupRequiredProperties { get; set; }
        public List<FieldValidationDefinition> Validations { get; set; }
        public List<string> ValidationMethods { get; set; }
        public List<ViewSectionDefinition> Sections { get; set; }
        public List<ViewHelpDefinition> Help { get; set; }
        [ManifestField(Help="Declare commandFlow keys and output variables on hosted panel Views.")] public List<HiddenVariableDefinition> HiddenVariables { get; set; }
        public List<ViewChartDefinition> Charts { get; set; }
        public bool BatchEditor {get;set;}
        [ManifestField(Help="SmartBox steps target responsive capture panels with method Load and methods=[]. Put charts in a separate View.")] public CommandPanel CommandPanel { get; set; }
        public bool QuoteSummary { get; set; }
        internal const int MaxProjectLinks=6;
        [ManifestField(Min=1,Max=MaxProjectLinks,Help="On a projectTitle header only. Map captions to distinct standalone Forms. Omit with roleMenu.")] public Dictionary<string,string> ProjectLinks { get; set; }
        public Dictionary<string,string> RoleMenu { get; set; }
        public List<ViewMetricCardDefinition> MetricCards { get; set; }
        public List<ViewLifecycleDefinition> LifecycleTrackers { get; set; }
        public List<ViewWebComponentDefinition> WebComponents { get; set; }

        public ViewDefinition()
        {
            Type = "capture";
            Properties = new List<string>();
            Methods = new List<string>();
            Options = new List<string>();
            Area = "application";
            LookupControls = new List<LookupControlDefinition>();
            ReadOnlyProperties = new List<string>();
            HiddenProperties = new List<string>();
            PropertyLabels = new Dictionary<string, string>();
            DefaultValues = new Dictionary<string, string>();
            LayoutColumns = null;
            Responsive = true;
            SingleLineProperties = new List<string>();
            RequiredProperties = new List<string>();
            LookupRequiredProperties = new List<string>();
            Validations = new List<FieldValidationDefinition>();
            ValidationMethods = new List<string>();
            Sections = new List<ViewSectionDefinition>();
            Help = new List<ViewHelpDefinition>();
            CalculatedFields = new List<CalculationDefinition>();
            ConditionalFields = new List<ConditionalFieldDefinition>();
            Guidance = new List<GuidanceDefinition>();
            HiddenVariables = new List<HiddenVariableDefinition>();
            Charts = new List<ViewChartDefinition>();
            MetricCards = new List<ViewMetricCardDefinition>();
            LifecycleTrackers = new List<ViewLifecycleDefinition>();
            WebComponents = new List<ViewWebComponentDefinition>();
        }

    }

    public sealed class FieldValidationDefinition
    {
        public string Property { get; set; }
        public bool Required { get; set; }
        public int? MinLength { get; set; }
        public int? MaxLength { get; set; }
        public string Format { get; set; }
        public string Pattern { get; set; }
        public bool MustBeTrue { get; set; }
        public decimal? Minimum { get; set; }
        public decimal? Maximum { get; set; }
        public bool ExclusiveMinimum { get; set; }
        public bool ExclusiveMaximum { get; set; }
        public string Message { get; set; }
        public string Example { get; set; }
        public string SourceConstraint { get; set; }
        [ManifestField(Help="File properties only. Comma-separated lowercase extensions. Pair with maxFileKiB.")] public string AllowedTypes { get; set; }
        [ManifestField(Min=0,Max=1048576,Help="Use a positive limit with allowedTypes.")] public int MaxFileKiB { get; set; }

        [ScriptIgnore]
        public Guid ValidationPatternGuid { get; set; }

        [ScriptIgnore]
        public string ValidationPatternName { get; set; }

        [ScriptIgnore]
        public string ValidationPatternExpression { get; set; }
    }

    public sealed class ConditionalFieldDefinition
    {
        public string Property { get; set; }
        public string Value { get; set; }
        public string Target { get; set; }
        public string WhenHidden { get; set; }
        public bool RequiredWhenVisible { get; set; }
    }

    public sealed class GuidanceDefinition
    {
        public string Name { get; set; }
        public string Property { get; set; }
        public string Value { get; set; }
        public string Text { get; set; }
    }

    public sealed class CalculationDefinition
    {
        public string Name { get; set; }
        public string Label { get; set; }
        public string Operation { get; set; }
        public string Left { get; set; }
        public string Right { get; set; }
    }

    public sealed class SectionCondition
    {
        public string Property { get; set; }
        public string Value { get; set; }
        public string WhenHidden { get; set; }
        public List<string> RequiredWhenVisible { get; set; }
    }

    public sealed class ViewSectionDefinition
    {
        public SectionCondition VisibleWhen { get; set; }
        public string Subtitle { get; set; }
        public string Title { get; set; }
        public List<string> Properties { get; set; }
        public ViewSectionDefinition() { Properties = new List<string>(); }
    }

    public sealed class ViewHelpDefinition
    {
        public string Property { get; set; }
        public string LinkText { get; set; }
        public string Title { get; set; }
        public string Body { get; set; }
        public ViewHelpDefinition() { LinkText = "More info"; }
    }

    public sealed class ViewChartDefinition
    {
        internal const string Types="column|bar|line|area|pie|donut";
        internal const string Controls="GenericChart|DynamicChart";
        internal const int MinHeight=180,MaxHeight=800,MaxDecimals=4;
        public string InformationOnlyReason { get; set; }
        [ManifestField(Min=0,Max=MaxDecimals,Help="DynamicChart with showLabels=true only. Omit on GenericChart.")] public int? ValueDecimals { get; set; }
        [ManifestField(Options=Controls,Help="GenericChart is the default for clickable charts.")] public string ControlType { get; set; }
        [ManifestField(Required=true)] public string Name { get; set; }
        [ManifestField(Required=true)] public string Title { get; set; }
        [ManifestField(Options=Types,Help="DynamicChart supports column, bar and line.")] public string Type { get; set; }
        [ManifestField(Required=true)] public string CategoryProperty { get; set; }
        [ManifestField(Required=true)] public string ValueProperty { get; set; }
        [ManifestField(Min=MinHeight,Max=MaxHeight)] public int Height { get; set; }
        public bool ShowLegend { get; set; }
        public bool ShowLabels { get; set; }
        public string EmptyState { get; set; }
        public ViewChartDefinition() { ControlType="GenericChart"; Type = "column"; Height = 275; EmptyState = "No data to display"; }
    }

    public sealed class ViewMetricCardDefinition
    {
        public string Property { get; set; }
        public string Label { get; set; }
        public string Tone { get; set; }
        public string Explanation { get; set; }
        public ViewMetricCardDefinition() { Tone = "neutral"; }
    }

    public sealed class ViewLifecycleDefinition
    {
        public string Name { get; set; }
        public string Property { get; set; }
        public List<ViewLifecycleStageDefinition> Stages { get; set; }
        public ViewLifecycleDefinition() { Name = "Lifecycle"; Stages = new List<ViewLifecycleStageDefinition>(); }
    }

    public sealed class ViewLifecycleStageDefinition
    {
        public string Code { get; set; }
        public string Label { get; set; }
    }

    public sealed class HiddenVariableDefinition
    {
        [ManifestField(Required=true)] public string Name { get; set; }
        public string DataType { get; set; }
        public string DefaultValue { get; set; }
        public HiddenVariableDefinition() { DataType = "Text"; }
    }

    public sealed class FormDefinition
    {
        internal const string Flags = "no-tabs";
        internal const string BehaviorKinds = "load-form-list-click|refresh-list-form-submit|refresh-list-form-load";
        [ManifestField(Help="Form diagnostics. Command rules bind to hiddenVariables on hosted panel Views.")] public List<HiddenVariableDefinition> HiddenVariables { get; set; }
        [ManifestField(Required=true)] public string Name { get; set; }
        public bool UseLegacyTheme { get; set; }
        public bool? UseStyleProfile { get; set; }
        public bool? UseCommonHeader { get; set; }
        public bool? UseCommonFooter { get; set; }
        [ManifestField(Required=true,Min=1,Help="List every hosted View. A worklist tab alone does not supply a View.")] public List<string> Views { get; set; }
        [ManifestField(Options=Flags)] public List<string> Options { get; set; }
        [ManifestField(Options=BehaviorKinds)] public List<string> Behaviors { get; set; }
        public string Area { get; set; }
        public List<FormTabDefinition> Tabs { get; set; }
        public List<ListClickTabNavigationDefinition> ListClickTabNavigation { get; set; }
        public MasterDetailFormDefinition MasterDetail { get; set; }
        public GuidedJourneyDefinition GuidedJourney { get; set; }
        public WorkflowStartButtonDefinition WorkflowStartButton { get; set; }
        public CompletionButtonDefinition CompletionButton { get; set; }
        public FormPreFillDefinition PreFill { get; set; }
        public SubformEditor SubformEditor { get; set; }
        public List<ViewConnection> Connections { get; set; }
        public CommandFlow CommandFlow { get; set; }
        [ManifestField(Min=1,Help="Role names that may open this Form, as returned by application.roleAccess. Use [\"*\"] for everyone.")] public List<string> AllowedRoles { get; set; }
        public QuoteBasketDefinition QuoteBasket { get; set; }
        public string NavigateToForm { get; set; }
        public Dictionary<string, string> ViewTitles { get; set; }
        public Dictionary<string,ViewInstanceSettings> ViewSettings { get; set; }
        public Dictionary<string, string> UntitledViews { get; set; }

        public FormDefinition()
        {
            Views = new List<string>();
            Options = new List<string>();
            Behaviors = new List<string>();
            Area = "application";
            Tabs = new List<FormTabDefinition>();
            ListClickTabNavigation = new List<ListClickTabNavigationDefinition>();
            PreFill = new FormPreFillDefinition();
            ViewTitles = new Dictionary<string, string>();
            UntitledViews = new Dictionary<string, string>();
        }

        public string ResolveViewTitle(string viewName)
        {
            if (UntitledViews.Keys.Contains(viewName, StringComparer.OrdinalIgnoreCase)) return string.Empty;
            var custom = ViewTitles.FirstOrDefault(x => string.Equals(x.Key, viewName, StringComparison.OrdinalIgnoreCase));
            return string.IsNullOrWhiteSpace(custom.Key) ? viewName : custom.Value;
        }
    }

    public sealed class ViewWebComponentDefinition
    {
        public string Name { get; set; }
        public string ControlType { get; set; }
        public bool ReplaceBody { get; set; }
        public Dictionary<string, string> Properties { get; set; }
        public ViewWebComponentDataBindingDefinition DataBinding { get; set; }
        public List<ViewWebComponentEventDefinition> Events { get; set; }
        public ViewWebComponentDefinition()
        {
            ReplaceBody = true;
            Properties = new Dictionary<string, string>();
            Events = new List<ViewWebComponentEventDefinition>();
        }
    }

    public sealed class ViewWebComponentDataBindingDefinition
    {
        public string Property { get; set; }
        public string Method { get; set; }
        public bool ServerUserScoped { get; set; }
        public bool LoadOnVisible { get; set; }
    }

    public sealed class ViewWebComponentEventDefinition
    {
        public string Name { get; set; }
        public string Action { get; set; }
        public string SourceProperty { get; set; }
        public string Target { get; set; }

        public ViewWebComponentEventDefinition()
        {
            Target = "_self";
        }
    }

    public sealed class FormPreFillDefinition
    {
        public Dictionary<string, string> Values { get; set; }
        public bool? Enabled { get; set; }
        public string DisabledReason { get; set; }

        [ScriptIgnore]
        public bool EffectiveEnabled { get { return !Enabled.HasValue || Enabled.Value; } }

    }

    public sealed class WorkflowStartButtonDefinition
    {
        public string Name { get; set; }
        public string Text { get; set; }
        public string Tab { get; set; }
    }

    public sealed class CompletionButtonDefinition
    {
        public string Name { get; set; }
        public string Text { get; set; }
        public string Tab { get; set; }
        public string MessageTitle { get; set; }
        public string MessageBody { get; set; }
    }

    public sealed class GuidedJourneyDefinition
    {
        public string Title { get; set; }
        public string Description { get; set; }
        public bool ValidateOnContinue { get; set; }
        public string BackButtonText { get; set; }
        public string ContinueButtonText { get; set; }
        public List<GuidedJourneyStepDefinition> Steps { get; set; }

        public GuidedJourneyDefinition()
        {
            ValidateOnContinue = true;
            BackButtonText = "Back";
            ContinueButtonText = "Continue";
            Steps = new List<GuidedJourneyStepDefinition>();
        }
    }

    public sealed class GuidedJourneyStepDefinition
    {
        public string Code { get; set; }
        public string Label { get; set; }
        public string Title { get; set; }
        public string Description { get; set; }
        public string Tab { get; set; }
        public string Advance { get; set; }

        public GuidedJourneyStepDefinition() { Advance = "continue"; }
    }

    public sealed class MasterDetailFormDefinition
    {
        public string MasterView { get; set; }
        public string MasterKeyProperty { get; set; }
        public string MasterCreateMethod { get; set; }
        public string MasterUpdateMethod { get; set; }
        public string MasterReadMethod { get; set; }
        public string SaveButtonText { get; set; }
        public string SuccessMessageTitle { get; set; }
        public string SuccessMessageBody { get; set; }
        public List<MasterDetailChildDefinition> Details { get; set; }
        public MasterDetailReviewDefinition Review { get; set; }

        public MasterDetailFormDefinition()
        {
            MasterCreateMethod = "Create";
            MasterUpdateMethod = "Update";
            MasterReadMethod = "Read";
            SaveButtonText = "Save";
            SuccessMessageTitle = "Saved";
            SuccessMessageBody = "The record and its line items were saved successfully.";
            Details = new List<MasterDetailChildDefinition>();
        }
    }

    public sealed class MasterDetailReviewDefinition
    {
        public string View { get; set; }
        public string KeyProperty { get; set; }
        public string ReadMethod { get; set; }
        public string Tab { get; set; }
        public bool HiddenUntilSaved { get; set; }
        public MasterDetailReviewDefinition() { ReadMethod = "Read"; HiddenUntilSaved = true; }
    }

    public sealed class MasterDetailChildDefinition
    {
        public string View { get; set; }
        public string ForeignKeyProperty { get; set; }
        public string CreateMethod { get; set; }
        public string UpdateMethod { get; set; }
        public string DeleteMethod { get; set; }
        public string ListMethod { get; set; }

        public MasterDetailChildDefinition()
        {
            CreateMethod = "Create";
            UpdateMethod = "Update";
            DeleteMethod = "Delete";
            ListMethod = "List";
        }
    }

    public sealed class ListClickTabNavigationDefinition
    {
        public string SourceView { get; set; }
        public string TargetTab { get; set; }
    }

    public sealed class FormTabDefinition
    {
        public string Name { get; set; }
        public List<string> Views { get; set; }
        public WorklistDefinition Worklist { get; set; }

        public FormTabDefinition() { Views = new List<string>(); }
    }

    public sealed class WorklistDefinition
    {
        public string ProcessFolder { get; set; }
        internal string FolderFilter()
        {
            return new JavaScriptSerializer().Serialize(new object[]{
                new {type="filter",field="WorklistItemStatus",compareOperator="NotEqual",value="3",logicOperator="AndBracket",valueType="Integer"},
                new {type="filter",field="ProcessFolder",compareOperator="Equal",value=ProcessFolder,displayValue=ProcessFolder,logicOperator="And",valueType="String"},
                new {type="sort",sortfield="eventStartDate",order="Descending"}});
        }
        public int Rows { get; set; }
        public int RefreshIntervalSeconds { get; set; }
        public bool ShowToolbar { get; set; }
        public bool ShowFilter { get; set; }
        public bool ShowSearch { get; set; }
        public bool EnableSearch { get; set; }
        public string Height { get; set; }
        public bool OpenTaskInNewWindow { get; set; }
        public List<string> Actions { get; set; }

        public WorklistDefinition()
        {
            Rows = 20;
            RefreshIntervalSeconds = 300;
            ShowToolbar = true;
            ShowFilter = true;
            EnableSearch = true;
            Height = "445px";
            OpenTaskInNewWindow = true;
            Actions = new List<string> { "viewWorkflow", "sleep", "redirect", "release", "share" };
        }
    }

    public sealed class LookupSourceDefinition
    {
        public string Name { get; set; }
        public string SmartObject { get; set; }
        public string Method { get; set; }
        public string ValueProperty { get; set; }
        public string DisplayProperty { get; set; }
        public string AdminForm { get; set; }

        public LookupSourceDefinition() { Method = "List"; }
    }

    public sealed class LookupControlDefinition
    {
        public string Property { get; set; }
        public string Lookup { get; set; }
        public bool AllowEmptySelection { get; set; }
        public CascadeDefinition Cascade { get; set; }
    }

    public sealed class CascadeDefinition
    {
        public string ParentProperty { get; set; }
        public bool ReloadOnChange { get; set; }
        public string PendingText { get; set; }
        public string ParentJoinProperty { get; set; }
        public string ChildJoinProperty { get; set; }
    }

    public sealed class VerificationOptions
    {
        public List<string> ExpectedViews { get; set; }
        public List<string> ExpectedForms { get; set; }
        public bool SmokeTestRuntime { get; set; }
        public string RuntimeBaseUrl { get; set; }

        public VerificationOptions()
        {
            ExpectedViews = new List<string>();
            ExpectedForms = new List<string>();
            SmokeTestRuntime = true;
            RuntimeBaseUrl = "http://localhost/Runtime";
        }
    }

    internal sealed class CliException : Exception
    {
        public CliException(string message) : base(message) { }
    }
}

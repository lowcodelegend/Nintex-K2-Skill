using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;

namespace K2SmartFormsCli
{
    // Faults that K2 accepts and only the person using the page notices. Each has valid exceptions, so none stops a build.
    internal static partial class RuntimeState
    {
        static string ObjectPart(string smartObject){return (smartObject??"").Substring((smartObject??"").IndexOf('_')+1);}

        // Two records with the same date, or two dates of the same course, look identical in a drop-down.
        internal static IEnumerable<string> LookupTextWarnings(ApplicationOptions app)
        {
            var known=new HashSet<string>(app.Views.Select(v=>ObjectPart(v.SmartObject)).Concat((app.Lookups??new List<LookupSourceDefinition>()).Select(l=>ObjectPart(l.SmartObject))),StringComparer.OrdinalIgnoreCase);
            foreach(var lookup in app.Lookups??new List<LookupSourceDefinition>())
            {
                var shown=lookup.DisplayProperty??"";
                var other=Regex.Match(shown,@"\A(.+?)(Title|Name|Code)\z").Groups[1].Value;
                var own=Regex.Replace(lookup.ValueProperty??"",@"(Id|ID|Key|Code)\z","");
                string why=null;
                if(Regex.IsMatch(shown,@"(Date|Time|[a-z]On|Id|ID)\z"))why="A date or an ID alone does not say what the record is";
                else if(other!="" && (known.Contains(other) || own.StartsWith(other,StringComparison.OrdinalIgnoreCase)) && !other.Equals(own,StringComparison.OrdinalIgnoreCase) && !other.Equals(ObjectPart(lookup.SmartObject),StringComparison.OrdinalIgnoreCase))
                    why="Several records can belong to the same "+other+" and then look identical";
                if(why!=null)yield return "The drop-down source '"+lookup.Name+"' shows only "+shown+". "+why+", so people choose the wrong one. Show a text that tells the records apart, such as name and date together, from a stored label or a query column.";
            }
        }

        // The page reads this control when it creates a record, but nothing fills it for a new one.
        internal static IEnumerable<string> EmptyValueWarnings(ApplicationOptions app)
        {
            foreach(var form in app.Forms.Where(f=>f.CommandFlow!=null && f.CommandFlow.SmartBox && f.CommandFlow.Rules!=null))
            {
                var names=form.Views.Concat((form.Tabs??new List<FormTabDefinition>()).Where(t=>t.Views!=null).SelectMany(t=>t.Views)).ToList();
                var panels=app.Views.Where(v=>names.Contains(v.Name) && v.CommandPanel!=null && v.CommandPanel.Rows!=null).ToList();
                var silent=panels.SelectMany(PanelControls).Where(c=>c.Kind=="DataLabel" || c.ReadOnly && (c.Kind=="TextBox" || c.Kind=="TextArea")).ToDictionary(c=>c.Name,c=>c.Label);
                foreach(var hidden in panels.Where(v=>v.HiddenVariables!=null).SelectMany(v=>v.HiddenVariables).Where(h=>string.IsNullOrEmpty(h.DefaultValue)))silent[hidden.Name]=hidden.Name;
                Func<string,string> source=name=>app.Views.Where(v=>v.Name==name).Select(v=>v.SmartObject).FirstOrDefault();
                var rules=form.CommandFlow.Rules.Where(r=>r!=null).ToList();
                var said=new HashSet<string>();
                foreach(var step in rules.Where(r=>r.Steps!=null).SelectMany(r=>r.Steps).Where(s=>s!=null && s.Method=="Create" && s.Inputs!=null))
                foreach(var input in step.Inputs.Where(i=>i.Value!=null && silent.ContainsKey(i.Value)))
                {
                    var target=source(step.View);
                    // Opening a saved record of the same kind also fills the control. That does not help a new one.
                    var filled=rules.Any(r=>
                        r.Transfers!=null && r.Transfers.Any(t=>t.Key==input.Value && !Blank(t.Value) && !(t.Value.StartsWith("@") && source(r.Source)==target)) ||
                        r.Steps!=null && r.Steps.Any(s=>s!=null &&
                            (s.Transfers!=null && s.Transfers.Any(t=>t.Key==input.Value && !Blank(t.Value) && !(t.Value.StartsWith("@") && source(r.Source)==target)) ||
                             s.Outputs!=null && s.Outputs.ContainsValue(input.Value) && !(s.Method=="Load" && source(s.View)==target))));
                    if(!filled && said.Add(input.Value))
                        yield return form.Name+" saves "+input.Key+" from '"+silent[input.Value]+"' ("+input.Value+"), which people cannot type in and no rule fills for a new record. It is stored empty, and a workflow that reads it can stop later. Fill it when the person chooses the related record, or leave the property out.";
                }
            }
        }
        static bool Blank(string value){return string.IsNullOrEmpty(value) || value=="#";}

        internal static IEnumerable<string> DesignWarnings(ApplicationOptions app)
        {
            return app.Views.SelectMany(PanelWarnings).Concat(TypedKeyWarnings(app)).Concat(TaskListWarnings(app)).Concat(UnlinkedFormWarnings(app)).Concat(LookupTextWarnings(app)).Concat(EmptyValueWarnings(app));
        }

        internal static void TestDesignWarnings()
        {
            var pick=new LookupSourceDefinition{Name="Slots",SmartObject="T_Slot",ValueProperty="SlotId",DisplayProperty="SlotDate"};
            var app=new ApplicationOptions{Lookups=new List<LookupSourceDefinition>{pick},Forms=new List<FormDefinition>(),
                Views=new List<ViewDefinition>{new ViewDefinition{Name="T.Rooms",SmartObject="T_Room"}}};
            Action<string,bool> shows=(property,warned)=>{pick.DisplayProperty=property;
                if(LookupTextWarnings(app).Any()!=warned)throw new CliException("Wrong drop-down text warning for "+property+".");};
            shows("SlotDate",true);shows("SlotId",true);shows("RoomName",true);shows("SlotCode",false);shows("SlotName",false);shows("SlotLabel",false);shows("Name",false);shows("Location",false);

            var box=new PanelControl{Name="txtRoom",Kind="TextBox",Label="Room",ReadOnly=true};
            var edit=new ViewDefinition{Name="T.Edit",SmartObject="T_Job",HiddenVariables=new List<HiddenVariableDefinition>(),
                CommandPanel=new CommandPanel{Method="Load",Rows=new List<PanelRow>{new PanelRow{Cells=new List<PanelControl>{box}}}}};
            var room=new ViewDefinition{Name="T.Room",SmartObject="T_Room"};
            var create=new SmartBoxStep{View="T.Edit",Method="Create",Inputs=new Dictionary<string,string>{{"RoomName","txtRoom"}}};
            var load=new SmartBoxStep{View="T.Edit",Method="Load",Outputs=new Dictionary<string,string>{{"RoomName","txtRoom"}}};
            var form=new FormDefinition{Name="T.Home",Views=new List<string>{"T.Edit"},CommandFlow=new CommandFlow{SmartBox=true,Rules=new List<CommandRule>{
                new CommandRule{Source="Init",Transfers=new Dictionary<string,string>{{"txtRoom","#"}}},new CommandRule{Source="btnSave",Steps=new List<SmartBoxStep>{create}},
                new CommandRule{Source="T.Jobs",Steps=new List<SmartBoxStep>{load}}}}};
            app=new ApplicationOptions{Views=new List<ViewDefinition>{edit,room},Forms=new List<FormDefinition>{form}};
            if(!EmptyValueWarnings(app).Single().Contains("RoomName"))throw new CliException("A value that nothing fills needs a warning.");
            box.ReadOnly=false;if(EmptyValueWarnings(app).Any())throw new CliException("People can type into this control.");
            box.ReadOnly=true;load.View="T.Room";if(EmptyValueWarnings(app).Any())throw new CliException("A related record fills this control.");
        }
    }
}

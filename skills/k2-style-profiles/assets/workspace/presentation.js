    var options = __OPTIONS__;
    var words = __LEXICON__;
    var arabic = false, role = "", languageKey = "k2." + application + ".language";
    // Respect an explicit K2 test locale or the native direction on first use.
    var testCulture=new URLSearchParams(location.search).get("_ui-culture") || "";
    var chosenLanguage;
    try { chosenLanguage=localStorage.getItem(languageKey); } catch (_) {}
    arabic=!!(options.arabic && (testCulture ? /^ar(?:-|$)/i.test(testCulture) :
      (chosenLanguage ? chosenLanguage==="ar" : html.dir==="rtl")));
    function phrase(en) { return arabic && Object.prototype.hasOwnProperty.call(words,en) ? words[en] : en; }
    function node(tag, parent, caption) {
      var el = document.createElement(tag);
      if (caption) el.textContent = phrase(caption);
      parent.appendChild(el);
      return el;
    }
    function updateText(el,value) {
      if (el.textContent !== value) el.textContent = value;
    }

    // Localize generated guide sentences only. Match a known template, keep
    // the original values in the Form, and restore the exact English on switch.
    var guidePatterns=Object.keys(words).filter(function (key) {return key.includes("{0}");}).map(function (key) {
      var parts=key.split(/\{\d+\}/).map(function (s) {return s.replace(/[.*+?^$()|[\]\\]/g,"\\$&");});
      return {match:new RegExp("^"+parts.join("(.+?)")+"$"),ar:words[key]};
    });
    function guideCaption(el,value) {
      var panel=el.closest("[data-application-guide]");
      if (!panel) return;
      var name=el.getAttribute("name");
      if (name==="lblRoute") {
        var legs=value.split(" → ").map(function (part) {
          var m=/^(.+) \((Reviewer|Manager|Finance), (\d+) working days?(?:, (optional|from .+))?\)$/.exec(part);
          if (!m) return part;
          var days=m[3]==="2" ? words["two working days"] : m[3]+" "+(Number(m[3])>2 && Number(m[3])<11 ? words["working days"] : words["working day"]);
          var extra=!m[4]?"":("، "+(m[4]==="optional" ? words.optional : m[4].replace(/^from /,words.from+" ")));
          return "\u2068"+m[1]+"\u2069 ("+words[m[2]]+"، "+days+extra+")";
        });
        return legs.join(" ← ");
      }
      if (!["lblExample","lblTryNew","lblTryLines","lblStageTerm"].includes(name) && !el.matches(".panel-header-text")) return;
      for (var pattern of guidePatterns) {
        var parts=pattern.match.exec(value);
        if (!parts) continue;
        if (name==="lblTryNew") parts[1]=words["New "+parts[1]] || parts[1];
        return pattern.ar.replace(/\{(\d+)\}/g,function (_,i) {return "\u2068"+parts[Number(i)+1]+"\u2069";});
      }
    }
    function markGuide() {
      var title=form.querySelector('[name="lblRouteTitle"]');
      var view=title && title.closest(".view");
      if (!view || !view.querySelector('[name="lblHandoff"]')) return;
      view.dataset.applicationGuide="";
      view.querySelectorAll('.panel-header-text [data-sf-title],[name="lblRouteTitle"],[name="lblInstructions"],[name="lblTerms"],[name="lblStop"]').forEach(function (el) {
        el.setAttribute("role","heading");
        el.setAttribute("aria-level",el.hasAttribute("data-sf-title")?"2":"3");
      });
    }
    function localize() {
      if (!options.arabic) return;
      form.setAttribute("dir",arabic ? "rtl" : "ltr");
      form.setAttribute("lang",arabic ? "ar" : "en");
      form.querySelectorAll('[name="txtFind"] .input-control-watermark, [name="txtFind"] .watermark, [name="txtFind"] [class*="watermark" i]').forEach(function (el) {
        if (!el.children.length && ["Search term",words["Search term"]].includes(el.textContent.trim())) updateText(el,phrase("Search term"));
      });
      form.querySelectorAll('input[placeholder],textarea[placeholder]').forEach(function (field) {
        var hint = field.dataset.baseHint || field.placeholder;
        if (!Object.prototype.hasOwnProperty.call(words,hint)) return;
        field.dataset.baseHint = hint;
        if (field.placeholder !== phrase(hint)) field.placeholder = phrase(hint);
      });
      // Update static captions only. Skip data labels, row values, free text and workflow payloads.
      form.querySelectorAll(".tab-text,.panel-header-text,.grid-header-text,.grid-column-header-text,.SourceCode-Forms-Controls-Web-Label,a.SourceCode-Forms-Controls-Web-Button,[data-k2-static],.input-control-watermark,.watermark").forEach(function (el) {
        if (el.closest(".grid-body-content, [contenteditable=true]")) return;
        var walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT), t;
        while ((t = walker.nextNode())) {
          var text = t.nodeValue.trim();
          if (!text) continue;
          if (t.guide && text!==t.guide.en && text!==t.guide.ar) delete t.guide;
          if (!t.guide && arabic) {
            var caption=guideCaption(el,text);
            if (caption && caption!==text) t.guide={en:text,ar:caption};
          }
          if (t.guide) {
            var wanted=arabic?t.guide.ar:t.guide.en;
            if (text!==wanted) t.nodeValue=wanted;
            continue;
          }
          if (t.k2Original && text !== t.k2Original && text !== words[t.k2Original]) delete t.k2Original;
          if (!t.k2Original && Object.prototype.hasOwnProperty.call(words,text)) t.k2Original = text;
          if (t.k2Original && text !== phrase(t.k2Original)) t.nodeValue = phrase(t.k2Original);
        }
        ["title","aria-label"].forEach(function (a) {
          var key = "data-base-" + a, base = el.getAttribute(key) || el.getAttribute(a);
          if (!base || !Object.prototype.hasOwnProperty.call(words,base)) return;
          if (!el.hasAttribute(key)) el.setAttribute(key,base);
          if (el.getAttribute(a) !== phrase(base)) el.setAttribute(a,phrase(base));
        });
      });
    }
    // Older generated records used separators in system captions. Limit
    // compatibility formatting to known outputs. Never edit native cell values,
    // narrative comments, documents, identifiers, stored history or inputs.
    function legacyCaptions() {
      var labels=form.querySelectorAll('[name$="Context"],[name="lblDetails"],[name="lblParticipation"],[name="lblRoute"],[name="filEvidence caption"]');
      function display(el,value) {
        if (!el || !el.textContent.trim() || el.textContent.trim()===value) {
          if (el) delete el.dataset.legacyText;
          return;
        }
        if (el.dataset.legacyText!==value) el.dataset.legacyText=value;
      }
      labels.forEach(function (el) {
        var key=el.getAttribute("name"), text=el.textContent.trim(), clean=text;
        if (key.endsWith("Context") && text.startsWith(application+"-")) {
          clean=text.replace(/^([A-Z]{3,4}-\d{6,})\s{2}\u00b7\s{2}([\s\S]+?)\s{2}\u00b7\s{2}([^\u00b7]+?)(?:\s{2}\u00b7\s{2}Round (\d+))?$/,
            function (_,ref,title,status,round) {return ref+"  "+title+" ("+status+(round?", round "+round:"")+")";});
        }
        if (key==="lblParticipation" && text==="Case role \u00b7 Participant") clean=phrase("Case role (participant)");
        if (key==="lblRoute") clean=text.replace(/^Initial route \u00b7 /,"Initial route is ");
        if (key==="filEvidence caption") clean=phrase(text.replace(/ \u00b7 (TXT, PDF or PNG up to 1 MiB)$/, " ($1)"));
        if (key==="lblDetails") clean=text.replace(/ \u00b7 Impact: (?![\s\S]* \u00b7 Impact: )/,"  Impact: ");
        display(el,clean);
      });
      function forCells(name,field,action,format) {
        var table=form.querySelector('.grid[name="'+application+'.'+name+'"]');
        if (!table) return;
        var columns=Array.from(table.querySelectorAll('td[role=columnheader] .grid-column-header-text'));
        function column(key) {
          return columns.findIndex(function (c) {return [key,words[key]].includes(c.textContent.trim());})+1;
        }
        var value=column(field),verb=action && column(action);
        if (!value && name==="Work calendar") value=column("Task Name");
        if (!value || (action && !verb)) return;
        table.querySelectorAll("tr[aria-rowindex]").forEach(function (tr) {
          function get(i) {return tr.querySelector('td[aria-colindex="'+i+'"] .runtime-list-item');}
          var el=get(value), code=verb && get(verb);
          if (el) display(el,format(el.textContent.trim(),code && code.textContent.trim()));
        });
      }
      forCells("Events","Note","Action Name",function (text,verb) {
        if (verb==="Assigned") return text.replace(" \u00b7 "," assigned to ");
        if (/^(Complete|Reject|Return|Approve|Decision recorded|Insert|AddWork|Skip|MoveUp|Escalate|Reminder)$/.test(verb))
          return text.replace(/ \u00b7(?: |$)/,". ");
        return text;
      });
      forCells("Work calendar","Stage",null,function (text) {
        return text.replace(/ \u00b7 ([^\u00b7]+) \u00b7 round (\d+)$/, " ($1, round $2)");
      });
    }
    // Retain K2's actual buttons, event handlers and role visibility. The
    // unstyled View groups them beside the session, apart from case actions.
    function applicationPages(header,start) {
      var panel=header.querySelector(".innerpanel");
      if (!panel || !start || !start.querySelector('[name="lblSession"]')) return;
      var links=panel.querySelector("[data-k2-pages]");
      var actions=[
        ["btnInsights","Compare claim totals and approved spending"],
        ["btnSchedule","Compare assigned stages and due dates"],
        ["btnSetup","Manage the review template and holidays"]
      ];
      actions.forEach(function (pair) {
        var el=start.querySelector('a.SourceCode-Forms-Controls-Web-Button[name="'+pair[0]+'"]');
        if (!el || el.getAttribute("role")!=="button" || !el.parentElement.matches(".editor-cell")) return;
        if (!links) {
          links=document.createElement("nav");
          links.dataset.k2Pages="";
          panel.insertBefore(links,panel.querySelector(":scope > [data-workspace-tools]"));
        }
        el.parentElement.dataset.k2PageOrigin="";
        el.dataset.k2Page=pair[0];
        el.title=pair[1];
        links.appendChild(el);
      });
      if (!links) return;
      links.setAttribute("aria-label",phrase("Reports and settings"));
      // A preview can suppress an existing control. It cannot grant access.
      var flag=form.querySelector('[name="dlbCanManage"]');
      var allow=Boolean(flag && /^(true|1)$/i.test(flag.textContent.trim()) && !["personal","pipeline"].includes(role));
      links.toggleAttribute("data-settings-available",allow);
      // Don't offer a full page navigation in the middle of a case edit.
      var active=form.querySelector(".form-tabs a.tab.selected");
      links.hidden=!links.querySelector(allow ? "a:not(.hidden)" : 'a:not(.hidden):not([name="btnSetup"])') ||
        !!(active && !["Home","About","Tasks"].includes(active.dataset.originalTab));
    }
    function relatedPages() {
      var settings=form.querySelector('[name="lblStageScope"]')?.closest(".root-table");
      if (settings) {
        settings.dataset.settingsPanel="";
        settings.querySelectorAll('[name="lblStageSettings"],[name="lblHolidays"],[name="lblClock"]').forEach(function (el) {
          el.setAttribute("role","heading");
          el.setAttribute("aria-level","3");
        });
        var message=settings.querySelector('[name="lblPolicyMessage"]');
        if (message) message.setAttribute("aria-live","polite");
      }
      var report=form.querySelector('[name="lblDeadlineHelp"]')?.closest(".root-table");
      if (report) report.dataset.schedulePanel="";
      [["Definition","settings",["Stage","Days","Role","Type"]],["Work calendar","deadlines",["Stage","Assigned","Due","Done %","Subject"]]].forEach(function (entry) {
        var table=form.querySelector('.grid[name="'+application+'.'+entry[0]+'"]');
        if (!table) return;
        if (fieldsMatch(table,entry[2])) table.dataset.pageTable=entry[1];
        else delete table.dataset.pageTable;
      });
    }
    function presentWorkspace(header) {
      var main = match[1].toLowerCase() === "home";
      var flag = main && form.querySelector('[name="dlbCanSwitch"]');
      var admin = !!(options.preview && flag && /^(true|1)$/i.test(flag.textContent.trim()));
      var tabs = Array.from(form.querySelectorAll(".form-tabs > .tab-box-tabs a.tab"));
      tabs.forEach(function (a) {
        var label = a.querySelector(".tab-text");
        if (label && !a.dataset.originalTab) a.dataset.originalTab = label.textContent.trim();
      });
      function visit(name) {
        var target = tabs.find(function (a) { return a.dataset.originalTab === name; });
        if (target && target.getAttribute("aria-disabled") !== "true") target.click();
      }
      var tools = form.querySelector("[data-workspace-tools]");
      if (!admin && role) { role=""; visit("Home"); }
      if (tools && tools.dataset.admin !== String(admin)) { tools.remove(); tools = null; }
      if (!tools && (admin || options.arabic)) {
        tools = document.createElement("div");
        tools.dataset.workspaceTools = application;
        tools.dataset.admin = String(admin);
        header.querySelector(".innerpanel").appendChild(tools);
        function picker(name,values,current,change) {
          var label = node("label",tools);
          node("span",label,name).dataset.k2Static = "";
          var select = node("select",label);
          select.dataset.k2Static = "";
          select.dataset.picker = name;
          values.forEach(function (v) { node("option",select,v[1]).value=v[0]; });
          select.value = current;
          select.addEventListener("change",function () { change(select.value); });
        }
        if (admin) {
          node("small",tools,"Preview uses your existing permissions").dataset.k2Static="";
          picker("Role", [["","Superuser"],["personal","Submitter"],["pipeline","Reviewer"],["operations","Manager"]],role,function (value) {
            role=value;
            presentWorkspace(header);
            visit(value==="pipeline" ? "Tasks" : "Home");
            window.dispatchEvent(new Event("resize"));
          });
        }
        if (options.arabic) picker("Language",[["en","English"],["ar","العربية"]],arabic?"ar":"en",function (value) {
          arabic=value==="ar";
          try { localStorage.setItem(languageKey,value); } catch (_) {}
          presentWorkspace(header);
          window.dispatchEvent(new Event("resize"));
        });
      }
      var start = main && form.querySelector('[name="btnNew"]')?.closest(".row");
      if (start) {
        var home = start.parentElement;
        var view = role || options.landing;
        home.dataset.landing = view;
        home.dataset.preview = role;
        applicationPages(header,start);
        categoryPicker(home,start);
        arrangeLists(home);
      }
      if (header.querySelector("[data-k2-identity]") && form.querySelector('[name$="Session"]')?.textContent.includes("\u00b7")) legacyCaptions();
      if (main) markGuide();
      else relatedPages();
      localize();
    }

    // One picker for the native, caller-scoped category lists. A new
    // choice replaces the previous filter. K2 still executes every read.
    function categoryPicker(home,start) {
      var filters=options.filters||[];
      if (!filters.length) return;
      var search=start.querySelector('[name="txtFind"]')?.closest(".editor-cell");
      var reset=start.querySelector('[name="btnRefresh"]');
      var menu=start.querySelector("select[data-chart-filter]");
      var selected=start.querySelector('[name="dlbFilterSource"]');
      var value=start.querySelector('[name="dlbFilterValue"]');
      function lookup(filter) {
        var grid=Array.from(home.querySelectorAll(".grid[name]")).find(function (el) {
          return el.getAttribute("name")===filter.summary;
        });
        var row=grid?.closest(".row");
        if (!row || !fieldsMatch(grid,filter.fields)) return {row:row};
        var entries=Array.from(grid.querySelectorAll(".grid-body tr[aria-rowindex]")).map(function (tr) {
          var cell=tr.querySelector('td[aria-colindex="1"] .runtime-list-item');
          var total=tr.querySelector('td[aria-colindex="2"] .runtime-list-item');
          if (!cell || !cell.textContent.trim() || !total || !total.textContent.trim()) return null;
          return {text:cell.textContent.trim(),cell:cell};
        });
        if (!entries.length || entries.includes(null) || new Set(entries.map(function (e) {return e.text;})).size!==entries.length)
          return {row:row};
        return {row:row,entries:entries};
      }
      var sources=filters.map(lookup);
      function fallback(){
        sources.forEach(function (src) {if (src.row) delete src.row.dataset.chartSource;});
        if (menu) menu.remove();
      }
      if (!search || !reset || sources.some(function (s) {return !s.entries;}) ||
          (filters.some(function (f){return f.tracked;}) && (!selected || !value))) { fallback(); return; }
      if (!menu) {
        menu=document.createElement("select");
        menu.dataset.chartFilter="";
        search.before(menu);
        menu.addEventListener("change",function () {
          var choice=menu.selectedOptions[0];
          if (!choice || !choice.value) { reset.click(); return; }
          var src=filters.find(function (f){return f.key===choice.dataset.group;});
          var entry=src && lookup(src).entries?.find(function (e){return e.text===choice.dataset.raw;});
          if (entry) entry.cell.click();
          else fallback();
        });
        // Older forms expose no selected value. Clear the picker on a new action.
        if (!selected && !home.dataset.filterListener) {
          home.dataset.filterListener="true";
          home.addEventListener("click",function(e) {
            if (e.target.closest('[name="btnFind"],[name="btnRefresh"],.GenericChartContainer')) {
              var current=start.querySelector("select[data-chart-filter]");
              if (current) current.value="";
            }
          },true);
        }
      }
      var lists=sources.map(function (s) {return s.entries.map(function (e) {return e.text;});});
      var stamp=JSON.stringify([arabic,lists]);
      if (menu.dataset.stamp!==stamp) {
        var previous=menu.value;
        menu.replaceChildren();
        node("option",menu,"All records").value="";
        filters.forEach(function (f,i) {
          var group=node("optgroup",menu);
          group.label=phrase(f.fields[0]);
          lists[i].forEach(function (text,j) {
            var option=node("option",group);
            option.textContent=text;
            option.dataset.group=f.key;
            option.dataset.raw=text;
            option.value=filters.length===1 ? text : JSON.stringify([f.key,text]);
          });
        });
        menu.value=previous;
        if (menu.selectedIndex<0) menu.selectedIndex=0;
        menu.dataset.stamp=stamp;
      }
      if (selected && value) {
        var active=Array.from(menu.options).find(function (o) {
          return o.dataset.group===selected.textContent.trim() && o.dataset.raw===value.textContent.trim();
        });
        var expected=active ? active.value : "";
        if(menu.value!==expected) menu.value=expected;
      }
      var option=menu.selectedOptions[0];
      // The closed select loses its optgroup label. Keep equal category
      // values distinguishable without parsing or translating business data.
      Array.from(menu.options).forEach(function (item) {
        if (!item.dataset.group) return;
        var raw=item.dataset.raw;
        updateText(item,item===option ? item.parentElement.label+" ("+raw+")" : raw);
      });
      menu.toggleAttribute("data-active",!!option?.dataset.group);
      menu.setAttribute("aria-label",phrase("Filter records"));
      menu.title=option?.dataset.group ? option.textContent : phrase("Filter records");
      sources.forEach(function (src) {src.row.dataset.chartSource="";});
    }
    function fieldsMatch(grid, expected) {
      var headings = grid.querySelectorAll(".grid-column-header-table td[role=columnheader] .grid-column-header-text");
      return headings.length===expected.length && expected.every(function (field,i) {
        var text=headings[i].textContent.trim();
        return text===field || (options.arabic && words[field]===text);
      });
    }

    // Only enhance known, read-only layouts. Keep K2's own cells, events,
    // selection, sorting and pager. Unrecognized/custom columns stay native.
    function arrangeLists(home) {
      var grid = home.querySelector('.grid[name="' + application + '.Register"]');
      var inbox = home.querySelector('.grid[name="' + application + '.Inbox"]');
      if (grid) {
        var fields = ["Reference","Subject","Submitted By","Department","Priority","Current Stage","Due Date","Status"];
        var legacy = ["Reference","Submitted By","Subject","Department","Status","Priority","Current Stage","Due Date"];
        var order = [fields,legacy].flatMap(function (items) {
          return [items,items.map(function (item) {return item==="Priority" ? "Amount" : item;})];
        }).find(function (items) {return fieldsMatch(grid,items);});
        var heading=grid.querySelector('[name="List section label"]');
        var toggle=grid.querySelector("[data-table-toggle]");
        if (order && heading) {
          grid.dataset.register="";
          if (grid.clientWidth>1080) delete grid.dataset.fullTable;
          grid.querySelectorAll('td[aria-colindex][role="columnheader"],td[aria-colindex][role="gridcell"]').forEach(function (cell) {
            var name=order[Number(cell.getAttribute("aria-colindex"))-1];
            if (name && cell.dataset.recordColumn!==name) cell.dataset.recordColumn=name;
            if (name==="Reference" || name==="Due Date") {
              var head=cell.querySelector(".grid-column-header-text");
              if (head) head.dataset.short=phrase(name==="Reference" ? "Ref" : "Due");
              var due=name==="Due Date" && cell.querySelector(".runtime-list-item");
              if (due && due.dataset.formatted===String(arabic)+due.textContent) return;
              if (due && /^\d{4}-\d{2}-\d{2}$/.test(due.textContent.trim())) {
                var date=new Date(due.textContent.trim()+"T00:00:00Z");
                due.dataset.formatted=String(arabic)+due.textContent;
                if (isFinite(date.getTime())) {
                  due.dataset.short=date.toLocaleDateString(arabic?"ar-AE":"en-GB",{day:"numeric",month:"short",timeZone:"UTC"})+"\n"+date.getUTCFullYear();
                }
              } else if (due) { delete due.dataset.short; delete due.dataset.formatted; }
            }
          });
          if (!toggle) {
            toggle=document.createElement("button");
            toggle.type="button";
            toggle.dataset.tableToggle="";
            heading.after(toggle);
            toggle.addEventListener("click",function () {
              grid.toggleAttribute("data-full-table");
              arrangeLists(home);
              window.dispatchEvent(new Event("resize"));
            });
          }
          updateText(toggle,phrase(grid.hasAttribute("data-full-table") ? "Fit columns" : "All columns"));
        } else {
          delete grid.dataset.register;
          if (toggle) toggle.remove();
        }
      }
      if (!inbox) return;
      var row=inbox.closest(".row"), title=inbox.querySelector(".grid-header-text [data-sf-title]");
      if (!row || !title || !fieldsMatch(inbox,["Reference","Subject","Event Type","Message","Created At"])) {
        if (row) delete row.dataset.updates;
        return;
      }
      row.dataset.updates="";
      // On older Forms the list starts collapsed. Wait for Runtime's first data
      // binding and never reverse a subsequent user collapse or expansion.
      if (!inbox.hasAttribute("data-opened") && inbox.querySelector("tr[aria-rowindex]")) {
        inbox.dataset.opened="";
        var manual=false;
        function chosen(e) { if (e.isTrusted) manual=true; }
        inbox.addEventListener("click",chosen,true);
        setTimeout(function () {
          inbox.removeEventListener("click",chosen,true);
          var expand=inbox.querySelector(".grid-header .expand-vertical");
          if (!manual && expand && expand.offsetWidth && window.matchMedia("(min-width:950px)").matches) expand.click();
        },200);
      }
      if (/^My updates\b/.test(title.textContent.trim())) updateText(title,phrase("Recent updates"));
      // Include useful event detail without echoing raw record numbers from
      // earlier notice formats. The native row still opens the authorized case.
      inbox.querySelectorAll("tr[aria-rowindex]").forEach(function (tr) {
        var event=tr.querySelector('td[aria-colindex="3"] .runtime-list-item');
        var message=tr.querySelector('td[aria-colindex="4"] .runtime-list-item');
        if (!event || !message) return;
        var value=message.textContent.trim(), kind=event.textContent.trim();
        if (kind==="Assignment") value=value.replace(/^Review \d+ \u00b7 /,"Review requested for ");
        if (kind==="Comment") value=value.replace(/^New comment on \d+$/,"New comment");
        if (kind==="Access") value=value.replace(/^Invited to \d+$/,"Access granted");
        if (kind==="Escalate" || kind==="Reminder") value=value.replace(/ \u00b7 \d+ \u00b7 due /," due ").replace(/^Escalate due /,"Escalation due ");
        if (value && value!==kind && !value.includes("\u00b7")) event.dataset.detail=value;
        else delete event.dataset.detail;
      });
      var table=inbox.querySelector(".grid-content-table");
      if (table) table.setAttribute("aria-label",phrase("Open a record from recent updates"));
    }

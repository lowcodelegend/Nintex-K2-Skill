# Manifest schema

```json
{
  "schemaVersion": 1,
  "name": "Corporate request workflow",
  "k2": {
    "designerHost": "smartforms",
    "host": "localhost",
    "port": 5555,
    "workflowPort": 5252,
    "integrated": true,
    "securityLabel": "K2"
  },
  "application": {
    "rootCategoryPath": "K2 Skills\\Corporate Workflow",
    "workflowCategoryName": "Corporate Workflow WFs"
  },
  "workflow": {
    "name": "CW Request Approval",
    "kind": "request-approval",
    "publish": true,
    "replaceExisting": false,
    "comment": "Initial request approval",
    "requestStatusUpdate": {
      "name": "Set Pending Approval Status",
      "smartObject": "MyService_app_WorkflowRequest",
      "method": "Update",
      "identifierProperty": "RequestId",
      "statusProperty": "Status",
      "statusValue": "Pending Approval",
      "approvedStatusValue": "Approved",
      "rejectedStatusValue": "Rejected"
    },
    "email": {
      "name": "Send Approval Notification",
      "from": "$environment:From Address",
      "to": ["$originator"],
      "subject": "Request awaiting approval",
      "body": "Review the request.",
      "html": false
    },
    "userTask": {
      "name": "Review Request",
      "assignees": ["K2:DOMAIN\\request.approvers"],
      "instructions": "Review the request and select an outcome.",
      "actions": ["Approve", "Reject"],
      "notification": {
        "enabled": true,
        "from": "$environment:From Address",
        "subject": "You have a new workflow task for {{request.Title}}",
        "body": "Dear {{task.participantName}},<br><br>Review {{request.Title}}.<br>{{task.worklistLink}}",
        "richText": true
      }
    },
    "smartForms": {
      "form": "Request Management",
      "startState": "Request Approval Start",
      "taskState": "Request Approval Task",
      "startRuleContains": "Create Button",
      "makeStartStateDefault": false,
      "workflowStripLocation": "bottom"
    }
  }
}
```

`application.rootCategoryPath` must already exist. `application.workflowCategoryName` is the leaf created beneath it and must equal `<application root leaf> WFs`; if omitted, the CLI derives that value. Never use `Workflow` or `Workflows` as a workflow category name because of K2 workflow-folder behavior. Neither category segments nor `workflow.name` may contain release/version suffixes because K2 maintains workflow versions internally. The runtime process full name is `<workflowCategoryName>\<workflow.name>`.

Kinds:

- `start-end`: generate the tested K2 Five schema-14 Start → End definition.
- Native IPC options: `callType` is single (default) or multiple. Multiple requires semicolon-delimited `instanceData` or a declared `instanceDataField`. Use `folio` or `folioDataField` for the native Folio row. `inputs` and `outputs` map child names to parent data-field names. None cannot return results; Multiple/All does not expose a scalar return mapper. See [workflow-layout.md](workflow-layout.md) for the tested widget and coupled wait flags.
- `stage-router` and `stage-task`: see [stage-routing.md](stage-routing.md) for explicit stage transitions, scalar input/result fields, one-or-more task actions, native child return mappings and the prototype compatibility boundary.
- `call-subworkflow`: generate Start → Call Sub Workflow → End using K2's native component. `workflow.callSubWorkflow.workflow` is the exact deployed `<category>\\<workflow>` full name; `account` defaults to `Originator`; `waitFor` is `none`, `all`, or `first`. Use `all` for one synchronous child and deploy that child first. This primitive does not invent case routing or child data mappings.
- `case-lifecycle`: generate a canonical case parent with one resolve/load activity, terminal and configured-stage decisions, eight synchronous child calls, and child-to-resolver loops. `caseLifecycle.resolverSmartObject`/`resolverMethod` performs the idempotent transition and upserts lifecycle state; `stateSmartObject`/`stateMethod` must be a normal Read contract. Map the parent case field through `resolverCaseIdInput` and `stateCaseIdInput`; the legacy `caseIdInput` may still supply both when the live method inputs have the same system name. `stageInstanceProperty`, `stageWorkflowProperty`, and `isTerminalProperty` are mapped into parent fields. `stageWorkflows` lists the eight exact child workflow full names in lifecycle order, while `workflowIds` maps those same names to their deployed Designer JSON process IDs. Each child must declare `childStageInstanceInput` as a scalar process field even when it is SmartForms-integrated.
- `request-approval`: generate the tested Human-example topology: SmartForm Start → pending status Update plus Originator Email → User Task → Decision → approved/rejected status Update plus Originator Email. Without `approvalMatrix`, every explicit `userTask.assignees` entry becomes a task destination. With `approvalMatrix`, generation adds resolver/has-approver nodes, assigns the task to `ApproverValue`, loops Approve through later stages, and treats `HasApprover=false` as completed approval; see [approval-matrices.md](approval-matrices.md). SmartForms mode requires exactly two task actions. The Update method and form must already exist. The form must expose the request SmartObject as its primary Create reference. The workflow maps that item reference's identifier into all status events, adds workflow-specific Start/Task states, and passes `SerialNo` plus `_state` to the task form.
- `json-file`: load `workflow.definitionFile` relative to the manifest. The JSON must have root `componentId=50001`, nodes, links, configuration, and an HTML5 start activity.

`publish=false` saves an editable designer draft. Publication requires `publish=true` and explicit activation. `replaceExisting` must be true to update an existing JSON process.

The designer environment is `smartforms`; it is an environment identifier from the hosted designer, not a server DNS name. For Integrated Windows authentication, set `integrated=true` and the installed Windows security label. For a non-integrated label such as `K2SQL`, set `integrated=false`, `securityLabel`, optional `domain`, `userName`, and `passwordEnvironmentVariable`. `workflowPort` defaults to `5252`. Never put a password in a workflow manifest; launch live commands through the `$k2-builder` environment-profile wrapper so its DPAPI-protected credential is exposed only to the child process.

Dynamic email/environment tokens include `$environment:<field>` and `$originator`. Direct `userTask.assignees` supports `$originator` and explicit K2 identity strings; it is required without a matrix and omitted when matrix resolver output is authoritative. Unsupported assignee tokens are rejected rather than substituted. `userTask.notification.enabled=true` selects K2's built-in task notification and requires `subject` and `body`. Those templates preserve free text and recognize `{{request.<Property>}}` for a property returned by the request SmartObject Read method, `{{task.participantName}}`, and `{{task.worklistLink}}`; set `richText=true` for HTML bodies. The worklist token emits K2's native hyperlink expression.

Set `email.enabled=false` only when the target environment has no working K2 Email activity. For non-SmartForms direct-routing workflows this removes the standalone email nodes while preserving pending status, task assignment, the two task-action decision branches, and approved/rejected status persistence. Record the missing mail capability as environment errata; disabling email is not evidence of successful delivery.

When `smartForms` is omitted, `userTask.formUrl` is required and the CLI uses the older custom-URL/data-field mode. `startRuleContains` selects the form rule that receives StartProcess; use a stable distinctive fragment such as `Create Button` or a dedicated final submit control. A supplied selector must match; the CLI refuses to integrate an unrelated default rule. Leave `makeStartStateDefault=false` when adding a workflow to an existing form unless changing its default runtime state is intentional.

The Start-state caption uses `smartForms.startButtonText`. Author requested success messages in the native rule. Verify title and body after check-in.

For a lifecycle parent use `startOnly=true`, an explicit primarySmartObject and a dedicated submission rule. A shared form normally keeps makeStartStateDefault=false. Verify IsDefault on the checked-in form. GetFormStates omits this flag. Only a dedicated Start may be the sole default. Task must never be default.

### Native SmartBox review

Use the [expense pattern](../../k2-builder/references/smartbox-expenses.md) to generate `kind: smartbox-review` and `smartBoxReview` with code, categories, ceiling, manager, finance and correction. It is a bounded graph for one claimant, a separate reviewer and a workflow execution identity. The workflow copies each submitted round, applies the frozen grouped policy and routes queries to the originator before a fresh Manager review. Share one method collection per SmartObject across Create, Load and Save references. Check publication, due dates, actual recipients and the same process ID on resubmission.

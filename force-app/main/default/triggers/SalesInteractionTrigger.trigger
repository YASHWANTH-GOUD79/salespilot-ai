trigger SalesInteractionTrigger on Sales_Interaction__c (after insert, after update, after delete, after undelete) {
    if (Trigger.isAfter) {
        if (Trigger.isUpdate) {
            SalesInteractionTriggerHandler.handleAfterUpdate(Trigger.new, Trigger.oldMap);
        } else {
            SalesInteractionTriggerHandler.handleAfterChange(
                Trigger.isDelete ? null : Trigger.new,
                Trigger.isInsert || Trigger.isUndelete ? null : Trigger.old
            );
        }
    }
}

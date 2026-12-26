/**
 * @description Schedulable wrapper launching SalesFollowUpBatch with configurable scope.
 *              Checks AsyncApexJob to prevent overlapping batch executions.
 *              Recommended schedule (manual activation only): '0 0 8 * * ?' (daily 8:00 AM).
 */
public with sharing class SalesReminderScheduler implements Schedulable {

    public static final Integer DEFAULT_BATCH_SCOPE = 200;
    public static final String RECOMMENDED_CRON = '0 0 8 * * ?';
    public static final String DEFAULT_JOB_NAME = 'SalesPilot Daily Follow-Up Scan';

    private Integer batchScope;

    public SalesReminderScheduler() {
        this.batchScope = DEFAULT_BATCH_SCOPE;
    }

    public SalesReminderScheduler(Integer batchScope) {
        this.batchScope = (batchScope == null || batchScope <= 0 || batchScope > 2000)
            ? DEFAULT_BATCH_SCOPE
            : batchScope;
    }

    public void execute(SchedulableContext sc) {
        Integer runningCount = [
            SELECT COUNT()
            FROM AsyncApexJob
            WHERE ApexClass.Name = 'SalesFollowUpBatch'
              AND Status IN ('Holding', 'Queued', 'Preparing', 'Processing')
        ];
        if (runningCount == 0) {
            Database.executeBatch(new SalesFollowUpBatch(), this.batchScope);
        }
    }

    /**
     * @description Helper to manually schedule the job once approved.
     *              Returns null if an identical job is already scheduled.
     */
    public static String scheduleDaily(String jobName, String cronExpr, Integer scopeSize) {
        String safeName = String.isBlank(jobName) ? DEFAULT_JOB_NAME : jobName;
        String safeCron = String.isBlank(cronExpr) ? RECOMMENDED_CRON : cronExpr;

        Integer existing = [
            SELECT COUNT()
            FROM CronTrigger
            WHERE CronJobDetail.Name = :safeName
              AND State IN ('WAITING', 'ACQUIRED', 'EXECUTING')
        ];
        if (existing > 0) {
            return null;
        }
        return System.schedule(safeName, safeCron, new SalesReminderScheduler(scopeSize));
    }
}

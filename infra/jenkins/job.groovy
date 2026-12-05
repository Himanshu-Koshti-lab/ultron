import jenkins.model.Jenkins
import org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition
import org.jenkinsci.plugins.workflow.job.WorkflowJob

def jenkins = Jenkins.get()
def job = jenkins.getItem('sample-service')
if (job == null) {
    job = jenkins.createProject(WorkflowJob, 'sample-service')
}
job.setDescription('Build, publish, and verify the sample service against local Nexus.')
job.setDefinition(new CpsFlowDefinition(new File('/source/Jenkinsfile').text, true))
job.save()

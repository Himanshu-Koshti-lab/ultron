import com.cloudbees.plugins.credentials.CredentialsScope
import com.cloudbees.plugins.credentials.SystemCredentialsProvider
import com.cloudbees.plugins.credentials.domains.Domain
import com.cloudbees.plugins.credentials.impl.UsernamePasswordCredentialsImpl

// Load the Nexus publisher account from .local/nexus-publisher.env, mounted as a Compose secret.
def file = new File('/run/secrets/nexus-publisher')
if (!file.canRead()) {
    println 'nexus-publisher: secret not mounted; add the Jenkins credential by hand'
    return
}
def values = [:]
file.eachLine { line ->
    def split = line.indexOf('=')
    if (split > 0) {
        values[line.substring(0, split).trim()] = line.substring(split + 1).trim()
    }
}
if (!values.NEXUS_USER || !values.NEXUS_PASSWORD) {
    println 'nexus-publisher: NEXUS_USER or NEXUS_PASSWORD missing from the secret'
    return
}

def credential = new UsernamePasswordCredentialsImpl(CredentialsScope.GLOBAL, 'nexus-publisher',
        'Nexus publisher, loaded from .local/nexus-publisher.env', values.NEXUS_USER, values.NEXUS_PASSWORD)
def store = SystemCredentialsProvider.getInstance().getStore()
def existing = store.getCredentials(Domain.global()).find { it.id == 'nexus-publisher' }
if (existing) {
    store.updateCredentials(Domain.global(), existing, credential)
} else {
    store.addCredentials(Domain.global(), credential)
}
println 'nexus-publisher: credential loaded'

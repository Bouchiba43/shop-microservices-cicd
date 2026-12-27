// Runs each time Jenkins starts. Writes the secret of each agent in a volume that
// the agents can read, so that nobody has to copy it from the web page.
import hudson.slaves.JNLPLauncher
import java.nio.file.Files
import java.nio.file.Paths
import java.nio.file.attribute.PosixFilePermissions
import jenkins.model.Jenkins

Jenkins.get().nodes.findAll { it.launcher instanceof JNLPLauncher }.each {
  def file = Paths.get('/var/agent-secrets', it.nodeName)
  Files.writeString(file, it.toComputer().jnlpMac)
  Files.setPosixFilePermissions(file, PosixFilePermissions.fromString('rw-------'))
}

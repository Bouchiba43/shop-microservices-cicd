// Runs each time Jenkins starts. Writes the secret of each agent in its own volume,
// so that nobody has to copy it and no agent can read the secret of another one.
import hudson.slaves.JNLPLauncher
import java.nio.file.Files
import java.nio.file.Paths
import java.nio.file.attribute.PosixFilePermissions
import jenkins.model.Jenkins

Jenkins.get().nodes.findAll { it.launcher instanceof JNLPLauncher }.each {
  def file = Paths.get('/var/agent-secrets', it.nodeName, 'secret')
  Files.createDirectories(file.parent)
  Files.writeString(file, it.toComputer().jnlpMac)
  Files.setPosixFilePermissions(file, PosixFilePermissions.fromString('rw-------'))
}

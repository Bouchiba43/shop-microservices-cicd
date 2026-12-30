// Runs each time Jenkins starts. Creates the job that tests each branch and pull
// request and shows the result on GitHub. It needs a token (`make github`): without
// one, GitHub allows too few requests.
// Not in jenkins.yaml: Jenkins reads that file before it loads the existing jobs,
// and then forgets the new ones until the next start.
import javaposse.jobdsl.plugin.JenkinsJobManagement
import javaposse.jobdsl.dsl.DslScriptLoader
import jenkins.model.Jenkins

def name = 'shop-branches'
if (new File('/run/secrets/GITHUB_TOKEN').text.trim() == 'none') {
  Jenkins.get().getItem(name)?.makeDisabled(true)
  return
}

new DslScriptLoader(new JenkinsJobManagement(System.out, [:], new File('.'))).runScript('''
  def (owner, repo) = System.getenv('PIPELINE_REPO').replaceFirst('[.]git$', '').tokenize('/')[-2..-1]
  multibranchPipelineJob('shop-branches') {
    description('Tests the branches and the pull requests. Never publishes or deploys.')
    branchSources {
      branchSource {
        source {
          github {
            id('shop')
            repoOwner(owner)
            repository(repo)
            configuredByUrl(false)
            repositoryUrl('')
            credentialsId('github')
            traits {
              // A branch with a pull request is built once, merged with main.
              gitHubBranchDiscovery { strategyId(1) }
              gitHubPullRequestDiscovery { strategyId(1) }
              // No discovery of forks: anybody could then run code on this PC.
              // main is built by shop-pipeline.
              headWildcardFilter {
                includes('*')
                excludes('main')
              }
            }
          }
        }
      }
    }
    factory { workflowBranchProjectFactory { scriptPath('Jenkinsfile') } }
    triggers { periodicFolderTrigger { interval('2m') } }
    orphanedItemStrategy { discardOldItems { numToKeep(5) } }
  }
''')
Jenkins.get().getItem(name).makeDisabled(false)

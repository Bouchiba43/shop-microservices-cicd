// Pipeline of the shop. Jenkins reads this file from Git (job shop-pipeline).
//
// `linux && !docker` is linux-agent: docker-agent also has the label linux, and is
// kept for the images and the deployments.

def notifySlack(String color, String result) {
  if (!env.SLACK_CHANNEL) {
    echo 'Slack is not set up: no message sent'
    return
  }
  slackSend(color: color, message: "${result}: <${env.BUILD_URL}|${env.JOB_NAME} #${env.BUILD_NUMBER}>")
}

pipeline {
  // Each stage chooses its agent.
  agent none

  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
    // Only the first stage reads Git.
    skipDefaultCheckout()
  }

  stages {
    // Read Git once, so that every stage works on the same commit even if someone
    // pushes during the build.
    stage('Checkout') {
      agent { label 'linux && !docker' }
      steps {
        checkout scm
        stash name: 'source'
      }
      post {
        cleanup { cleanWs() }
      }
    }

    // Compile once. The images are made from these same files.
    stage('Build') {
      matrix {
        agent { label 'linux && !docker' }
        axes {
          axis {
            name 'PART'
            values 'catalog-service', 'order-service', 'stock-service',
                   'notification-service', 'query-service', 'dashboard'
          }
        }
        stages {
          stage('Compile') {
            steps {
              unstash 'source'
              sh 'ci/build.sh "$PART"'
              stash name: "dist-${PART}", includes: "${PART}/dist/**"
              archiveArtifacts artifacts: "${PART}/dist/**", fingerprint: true
            }
          }
        }
        post {
          cleanup { cleanWs() }
        }
      }
    }

    stage('Tests') {
      parallel {
        stage('Unit tests') {
          agent { label 'linux && !docker' }
          steps {
            unstash 'source'
            sh 'ci/test.sh unit'
          }
          post {
            // A failed test makes the build yellow.
            always {
              junit '*/reports/unit.xml'
              archiveArtifacts artifacts: '*/reports/unit.xml', fingerprint: true
            }
            cleanup { cleanWs() }
          }
        }

        stage('HTTP tests') {
          agent { label 'linux && !docker' }
          steps {
            unstash 'source'
            sh 'ci/test.sh http'
          }
          post {
            always {
              junit '*/reports/http.xml'
              archiveArtifacts artifacts: '*/reports/http.xml', fingerprint: true
            }
            cleanup { cleanWs() }
          }
        }
      }
    }
  }

  post {
    success { notifySlack('good', 'Success') }
    unstable { notifySlack('warning', 'Unstable') }
    failure { notifySlack('danger', 'Failure') }
  }
}

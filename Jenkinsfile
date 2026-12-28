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

        // Red when ESLint finds a mistake: no image is made.
        stage('Code quality') {
          agent { label 'linux && !docker' }
          steps {
            unstash 'source'
            sh 'ci/lint.sh'
          }
          post {
            cleanup { cleanWs() }
          }
        }

        stage('Coverage') {
          agent { label 'linux && !docker' }
          steps {
            unstash 'source'
            sh 'ci/coverage.sh'
          }
          post {
            // Yellow when the tests run less than 70% of the lines
            success {
              recordCoverage(
                tools: [[parser: 'COBERTURA', pattern: '*/coverage/cobertura-coverage.xml']],
                sourceCodeRetention: 'LAST_BUILD',
                qualityGates: [[threshold: 70.0, metric: 'LINE', baseline: 'PROJECT', criticality: 'UNSTABLE']]
              )
            }
            cleanup { cleanWs() }
          }
        }
      }
    }

    // After the other tests: with them, the PC would not have enough memory.
    stage('Tests on other machines') {
      parallel {
        // Skipped when the agent is off: see "Windows agent" in the README.
        stage('Windows tests') {
          when {
            beforeAgent true
            expression { nodesByLabel('windows').size() > 0 }
          }
          agent { label 'windows' }
          options { timeout(time: 10, unit: 'MINUTES') }
          steps {
            unstash 'source'
            dir('stock-service') {
              bat 'npm ci --no-audit --no-fund'
              // Yellow for a failed test, red for any other problem
              catchError(buildResult: 'UNSTABLE', stageResult: 'UNSTABLE', catchInterruptions: false) {
                bat 'npm test'
              }
            }
          }
          post {
            cleanup { cleanWs() }
          }
        }

        // Skipped without the cluster: see "Temporary Jenkins agents" in the README.
        stage('Tests in a pod') {
          when {
            beforeAgent true
            environment name: 'K8S_AGENTS', value: 'true'
          }
          agent {
            kubernetes {
              yamlFile 'k8s/agents/pod.yaml'
              defaultContainer 'node'
            }
          }
          options { timeout(time: 10, unit: 'MINUTES') }
          steps {
            unstash 'source'
            dir('catalog-service') {
              sh 'npm ci --no-audit --no-fund'
              sh 'npm run build'
              catchError(buildResult: 'UNSTABLE', stageResult: 'UNSTABLE', catchInterruptions: false) {
                sh 'npm test'
              }
            }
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

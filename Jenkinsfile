// Pipeline of the shop. Jenkins reads this file from Git (job shop-pipeline).
//
// `linux && !docker` is linux-agent: docker-agent also has the label linux, and is
// kept for the images and the deployments.
//
// `cleanup` runs like `always`, but after it: the workspace is deleted last, even
// when a report is missing.

// The images are made only from a green build of the main job. The other job, which
// tests branches and pull requests with this same file, has a BRANCH_NAME.
def canPublish() {
  return env.BRANCH_NAME == null && currentBuild.currentResult == 'SUCCESS'
}

def toProduction() {
  return params.DEPLOY_ENV == 'production' && canPublish()
}

def notifySlack(String color, String result) {
  if (!env.SLACK_CHANNEL) {
    echo 'Slack is not set up: no message sent'
    return
  }
  slackSend(color: color, message: "${result}: version ${env.TAG} - <${env.BUILD_URL}|${env.JOB_NAME} #${env.BUILD_NUMBER}>")
}

def notifyEmail(String result) {
  // Without this, a problem with the mail server would make a green build red.
  try {
    mail(
      to: 'team@shop.local',
      subject: "${result}: shop ${env.TAG}",
      body: """\
Result: ${result}
Version: ${env.TAG}
Environment: ${params.DEPLOY_ENV}
Duration: ${currentBuild.durationString.replace(' and counting', '')}

Build: ${env.BUILD_URL}
Log: ${env.BUILD_URL}console
"""
    )
  } catch (Exception error) {
    echo "The email was not sent: ${error.message}"
  }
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

  parameters {
    choice(name: 'DEPLOY_ENV', choices: ['staging', 'production'],
           description: 'staging: deploy to staging only. production: staging, then production after an approval.')
    string(name: 'RELEASE_VERSION', defaultValue: '1.0', trim: true,
           description: 'Start of the version, for example 1.0. The build number is added: 1.0.42')
  }

  environment {
    TAG = "${params.RELEASE_VERSION}.${env.BUILD_NUMBER}"
  }

  stages {
    // Read Git once, so that every stage works on the same commit even if someone
    // pushes during the build.
    stage('Checkout') {
      agent { label 'linux && !docker' }
      steps {
        script {
          if (!(params.RELEASE_VERSION ==~ /\d+\.\d+/)) {
            error "RELEASE_VERSION must look like 1.0, not '${params.RELEASE_VERSION}'"
          }
          currentBuild.displayName = env.TAG
        }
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

    // Once for all the scans
    stage('Scan database') {
      when {
        beforeAgent true
        expression { canPublish() }
      }
      agent { label 'docker' }
      steps {
        unstash 'source'
        sh 'ci/scan.sh --prepare'
      }
      post {
        cleanup { cleanWs() }
      }
    }

    // Nothing is published here: one image could pass while another one fails.
    stage('Images') {
      when { expression { canPublish() } }
      failFast true
      matrix {
        agent { label 'docker' }
        axes {
          axis {
            name 'IMAGE'
            values 'catalog-service', 'order-service', 'stock-service',
                   'notification-service', 'query-service', 'gateway'
          }
        }
        stages {
          stage('Build and scan') {
            steps {
              unstash 'source'
              // The gateway also serves the dashboard.
              unstash "dist-${IMAGE == 'gateway' ? 'dashboard' : IMAGE}"
              sh 'VERSION="$TAG" docker compose -f deploy/compose.yml build "$IMAGE"'
              sh 'VERSION="$TAG" ci/scan.sh "$IMAGE"'
            }
          }
        }
        post {
          always { archiveArtifacts artifacts: 'reports/trivy-*.txt', allowEmptyArchive: true }
          cleanup { cleanWs() }
        }
      }
    }

    // The six images together, with a real PostgreSQL and Kafka
    stage('Integration tests') {
      when {
        beforeAgent true
        expression { canPublish() }
      }
      agent { label 'docker' }
      steps {
        unstash 'source'
        sh 'VERSION="$TAG" ci/integration.sh'
      }
      post {
        always {
          junit 'reports/integration.xml'
          archiveArtifacts artifacts: 'reports/integration.*', fingerprint: true
        }
        cleanup { cleanWs() }
      }
    }

    stage('Push') {
      when { expression { canPublish() } }
      matrix {
        agent { label 'docker' }
        axes {
          axis {
            name 'IMAGE'
            values 'catalog-service', 'order-service', 'stock-service',
                   'notification-service', 'query-service', 'gateway'
          }
        }
        stages {
          stage('Push to Docker Hub') {
            steps {
              unstash 'source'
              withCredentials([usernamePassword(credentialsId: 'dockerhub',
                                                usernameVariable: 'DOCKERHUB_USER',
                                                passwordVariable: 'DOCKERHUB_TOKEN')]) {
                sh 'VERSION="$TAG" ci/push.sh "$IMAGE"'
              }
            }
          }
        }
        post {
          cleanup { cleanWs() }
        }
      }
    }

    // One deployment at a time: the job does not run two builds together.
    stage('Staging') {
      when {
        beforeAgent true
        expression { canPublish() }
      }
      agent { label 'docker' }
      options { timeout(time: 10, unit: 'MINUTES') }
      steps {
        unstash 'source'
        withCredentials([string(credentialsId: 'staging-db-password', variable: 'DB_PASSWORD')]) {
          sh 'VERSION="$TAG" deploy/deploy.sh staging'
        }
      }
      post {
        always { archiveArtifacts artifacts: 'reports/staging.log', allowEmptyArchive: true }
        cleanup { cleanWs() }
      }
    }

    // Waits without an agent. It is a separate stage so that its time limit never
    // stops a deployment. No answer or "Abort": production does not change.
    stage('Approval') {
      when {
        beforeInput true
        expression { toProduction() }
      }
      options { timeout(time: 15, unit: 'MINUTES') }
      input {
        // Jenkins prepares this text at the start of the build, before TAG exists.
        message "Deploy version ${params.RELEASE_VERSION}.${env.BUILD_NUMBER} to production? Staging runs it: http://localhost:8081"
        ok 'Deploy'
      }
      steps {
        echo "Version ${env.TAG} is approved"
      }
    }

    // The same images as staging. If they fail, deploy.sh brings back the previous
    // version and the build is red.
    stage('Production') {
      when {
        beforeAgent true
        expression { toProduction() }
      }
      agent { label 'docker' }
      options { timeout(time: 15, unit: 'MINUTES') }
      steps {
        unstash 'source'
        withCredentials([string(credentialsId: 'production-db-password', variable: 'DB_PASSWORD')]) {
          sh 'VERSION="$TAG" deploy/deploy.sh production'
        }
      }
      post {
        always { archiveArtifacts artifacts: 'reports/production.log', allowEmptyArchive: true }
        cleanup { cleanWs() }
      }
    }
  }

  post {
    success {
      notifySlack('good', 'Success')
      notifyEmail('Success')
    }
    unstable {
      notifySlack('warning', 'Unstable')
      notifyEmail('Unstable')
    }
    failure {
      notifySlack('danger', 'Failure')
      notifyEmail('Failure')
    }
    // Also when nobody approves the deployment to production
    aborted { notifyEmail('Aborted') }
  }
}

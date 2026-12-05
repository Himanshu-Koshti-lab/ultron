pipeline {
    agent any
    options {
        disableConcurrentBuilds()
        skipDefaultCheckout()
        timeout(time: 30, unit: 'MINUTES')
    }
    stages {
        stage('Copy local source') {
            steps {
                deleteDir()
                sh '''
                    cp -R /source/config /source/scripts .
                    mkdir -p apps/sample-service
                    cp -R /source/apps/sample-service/src apps/sample-service/
                    for file in pom.xml Dockerfile .dockerignore; do
                        cp "/source/apps/sample-service/$file" apps/sample-service/
                    done
                '''
            }
        }
        stage('Test and publish JAR') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'nexus-publisher', usernameVariable: 'NEXUS_USER', passwordVariable: 'NEXUS_PASSWORD')]) {
                    sh 'bash scripts/deliver.sh jar'
                }
            }
        }
        stage('Build and push image') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'nexus-publisher', usernameVariable: 'NEXUS_USER', passwordVariable: 'NEXUS_PASSWORD')]) {
                    sh 'bash scripts/deliver.sh image'
                }
            }
        }
        stage('Verify published artifacts') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'nexus-publisher', usernameVariable: 'NEXUS_USER', passwordVariable: 'NEXUS_PASSWORD')]) {
                    sh 'bash scripts/deliver.sh verify'
                }
            }
        }
    }
}

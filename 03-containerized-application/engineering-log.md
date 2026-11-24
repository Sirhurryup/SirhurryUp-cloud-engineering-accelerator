
# Project 03 — Northstar Container Services

## Engineering Log

**Project:** Northstar Container Services  
**Organization:** SirhurryUp Corporation  
**Deployment Date:** November 23, 2026  
**Environment:** AWS Sandbox — us-east-1  
**Status:** Deployed, validated, and infrastructure cleaned up

---

## 1. Business Problem

I designed Northstar Container Services to address a common operational challenge: deploying a Python web application consistently across development and cloud environments.

Traditional application deployments can introduce differences in Python versions, installed dependencies, and runtime configurations.

My objective was to package a Flask application into a portable Docker image, deploy it to AWS EC2, and validate its behavior under normal and failure conditions.

## 2. Engineering Objectives

I established the following objectives:

1. Develop a Python Flask application with a health-check endpoint.
2. Containerize the application using Docker.
3. Replace Flask's development server with Gunicorn.
4. Build an AMD64-compatible image from my Apple Silicon MacBook Pro.
5. Transfer the deployment artifact securely through private Amazon S3.
6. Deploy the container on an Ubuntu EC2 instance.
7. Administer EC2 through AWS Systems Manager without inbound SSH.
8. Validate application availability, resource utilization, and recovery behavior.
9. Document failures, troubleshooting, and operational limitations.
10. Remove project-specific AWS resources without disrupting shared infrastructure.

## 3. Project Outcome

I successfully deployed Northstar Container Services on AWS EC2 using Docker and Gunicorn.

The `/health` endpoint returned HTTP 200 with the expected JSON response.

I verified container resource utilization, host memory availability, Gunicorn startup logs, and application availability following a Docker Engine restart.

I also investigated container termination and restart-policy behavior. Automatic recovery from an unexpected application-process crash was not conclusively demonstrated and remains an outstanding validation item.

After completing the deployment tests, I terminated the dedicated EC2 instance while preserving the existing shared VPC and other reusable infrastructure.


## 4. Architecture and Engineering Decisions

### 4.1 Architecture Overview

I designed Northstar Container Services as a single-instance, containerized web application deployed in my AWS Sandbox account.

The application followed this deployment workflow:

1. I developed and tested the Flask application on my Apple Silicon MacBook Pro.
2. I packaged the application and its Python dependencies into a Docker image.
3. I configured Gunicorn as the application server.
4. I built a Linux AMD64 image compatible with the target EC2 instance.
5. I exported the image as a compressed archive.
6. I uploaded the archive to a private Amazon S3 bucket.
7. I launched an Ubuntu EC2 instance within my existing AWS lab VPC.
8. I accessed the instance through AWS Systems Manager Session Manager.
9. I downloaded the image archive from S3 using the instance's IAM role.
10. I loaded the image into Docker and started the application container.

### 4.2 Architecture Components

| Component | Implementation | Engineering Rationale |
|---|---|---|
| Development workstation | Apple Silicon MacBook Pro | Local application development and Docker builds |
| Application | Python Flask | Lightweight HTTP application with a dedicated health endpoint |
| Application server | Gunicorn 23.0.0 | Production-oriented WSGI server instead of Flask's development server |
| Container runtime | Docker | Consistent application packaging and runtime isolation |
| Container image | Linux AMD64 | Compatibility with the x86_64 EC2 processor architecture |
| Artifact storage | Private Amazon S3 bucket | Controlled delivery of the deployment image |
| Compute | EC2 t2.micro, Ubuntu 24.04 LTS | Small, low-cost Linux deployment environment |
| Networking | Existing sirhurryup-lab-vpc | Reuse of established lab infrastructure |
| Remote administration | AWS Systems Manager Session Manager | Administrative access without opening inbound SSH |
| Authorization | EC2 IAM role | AWS API access without storing static credentials on the instance |
| Recovery configuration | Docker restart policy: unless-stopped | Restart behavior for supported container and daemon lifecycle events |

### 4.3 Reusing Existing Infrastructure

I deployed the instance into the existing `sirhurryup-lab-vpc` and its public subnet, `sirhurryup-lab-public-1a`.

I chose to reuse this infrastructure rather than create another VPC because the project did not require a separate network boundary.

This decision reduced resource duplication and simplified infrastructure cleanup.

I also configured the instance with no inbound security group rules. Application validation occurred locally on the EC2 host through `localhost:8000`.

Although the instance was deployed in a public subnet, the application was not intentionally exposed through a public HTTP endpoint.

### 4.4 Architecture Tradeoffs

**Single EC2 instance**

I selected a single EC2 instance to keep the deployment understandable and inexpensive.

This architecture does not provide high availability. If the instance becomes unavailable, the application becomes unavailable.

**S3 image delivery instead of a container registry**

I transferred the Docker image as a compressed archive through private Amazon S3.

This demonstrated image portability and AWS IAM-based artifact retrieval without introducing a container registry.

For a larger production deployment, I would evaluate Amazon ECR for image versioning, distribution, and integration with deployment pipelines.

**Two Gunicorn workers**

I configured Gunicorn with two synchronous workers.

This provided a simple multi-worker application server, but I did not perform load testing to establish throughput or capacity.

**No public application ingress**

I validated the application through the EC2 host's loopback interface rather than opening port 8000 to the internet.

This reduced the exposed attack surface while still allowing me to verify the containerized application.

### 4.5 Architecture Limitations

I identified the following limitations:

- The deployment has no load balancer or multi-instance redundancy.
- There is no automated deployment pipeline.
- Application health is checked manually rather than through a continuous monitoring service.
- The Docker restart policy is configured, but automatic recovery from an unexpected application-process crash was not conclusively validated.
- The project does not establish production readiness through load, security, or resilience testing.

These limitations are intentional or documented boundaries of the Project 03 learning scope.


## 5. Implementation and Validation Evidence

### 5.1 Local Application Development

I developed a Python Flask application with two HTTP endpoints:

- `/` — Returns the Northstar Container Services welcome message.
- `/health` — Returns a JSON health response.

I initially tested the application using Flask's development server and verified that both endpoints returned HTTP 200.

For container deployment, I replaced the development server with Gunicorn 23.0.0.

My Dockerfile used Python 3.11-slim as the base image, installed dependencies from `requirements.txt`, copied the application source, and started Gunicorn with two synchronous workers listening on port 8000.

### 5.2 Cross-Architecture Docker Build

My MacBook Pro uses Apple Silicon (ARM64), while my target EC2 instance uses an x86_64 processor.

I explicitly built a Linux AMD64 image to ensure compatibility with the deployment environment.

```bash
docker buildx build \
  --platform linux/amd64 \
  -t northstar-flask:v2-amd64 \
  --load .
```

I verified the image architecture:

```bash
docker image inspect northstar-flask:v2-amd64 \
  --format '{{.Os}}/{{.Architecture}}'
```

Observed result:

```text
linux/amd64
```

I then exported the image as a compressed deployment artifact:

```bash
docker save northstar-flask:v2-amd64 | gzip > northstar-flask-v2-amd64.tar.gz
```

### 5.3 Secure Artifact Transfer

I uploaded the compressed Docker image to the private S3 bucket:

`northstar-container-artifacts-24`

The bucket used S3 Block Public Access and server-side encryption with Amazon S3 managed keys (SSE-S3).

On EC2, I downloaded the artifact using the AWS CLI and the instance's IAM role:

```bash
aws s3 cp \
  s3://northstar-container-artifacts-24/northstar-flask-v2-amd64.tar.gz \
  /tmp/northstar-flask-v2-amd64.tar.gz
```

I loaded the image into the EC2 Docker runtime:

```bash
gunzip -c /tmp/northstar-flask-v2-amd64.tar.gz | sudo docker load
```

The successful download demonstrated that the instance had effective permission to retrieve the required S3 object without manually configuring static AWS credentials.

### 5.4 Container Deployment on EC2

I launched the application container using:

```bash
sudo docker run -d \
  --name northstar-app \
  --restart unless-stopped \
  -p 8000:8000 \
  northstar-flask:v2-amd64
```

I confirmed the container was running using:

```bash
sudo docker ps
```

I validated the application health endpoint directly from the EC2 host:

```bash
curl -i http://localhost:8000/health
```

Observed response:

```text
HTTP/1.1 200 OK
Server: gunicorn
Content-Type: application/json
Content-Length: 21

{"status":"healthy"}
```

This confirmed that the Flask application was responding through Gunicorn inside the Docker container.

The test did not establish public internet accessibility because I did not configure inbound security group access to port 8000.

### 5.5 Container Resource Utilization

I inspected container utilization using:

```bash
sudo docker stats --no-stream northstar-app
```

Observed measurements:

| Metric | Value |
|---|---|
| CPU utilization | 0.04% |
| Container memory usage | 45.93 MiB |
| Container memory percentage | 4.82% |
| Container process count | 3 |
| Network I/O | 2.37 kB / 1.43 kB |

I also inspected host memory using:

```bash
free -h
```

The EC2 instance reported approximately:

- 952 MiB total memory
- 437 MiB used memory
- 515 MiB available memory

These measurements represented an idle or lightly exercised application, not a load-tested production workload.

### 5.6 Application Logs

I inspected application startup logs using:

```bash
sudo docker logs northstar-app
```

Gunicorn reported that it was listening on `0.0.0.0:8000` and had started two synchronous workers.

The supplied startup logs did not show application startup errors.

### 5.7 Recovery Testing

I configured the container with Docker's `unless-stopped` restart policy.

I inspected the configuration using:

```bash
sudo docker inspect northstar-app \
  --format 'Policy={{.HostConfig.RestartPolicy.Name}} RestartCount={{.RestartCount}} Status={{.State.Status}}'
```

Observed result:

```text
Policy=unless-stopped RestartCount=0 Status=running
```

**Explicit container termination**

I executed `sudo docker kill northstar-app` during recovery testing.

The container exited, and the restart count remained zero. I restored availability manually using `sudo docker start northstar-app`.

This demonstrated manual recovery but did not demonstrate automatic restart after an unexpected process crash.

**Application-process failure simulation**

I attempted additional process-level failure simulations. These attempts did not conclusively terminate the application's main process, so they did not provide valid evidence of automatic crash recovery.

**Docker Engine restart**

I restarted Docker Engine using:

```bash
sudo systemctl restart docker
```

Afterward, I inspected the container:

```text
RestartCount=0 Status=running
```

I then requested the health endpoint again and received HTTP 200 with:

```json
{"status":"healthy"}
```

This confirmed that the application was available after the Docker Engine restart.

I did not establish whether the container process itself restarted during that operation, and I did not conclusively validate automatic recovery from an unexpected application-process crash.

### 5.8 Validation Summary

| Validation | Result |
|---|---|
| Flask application endpoints | PASS |
| Gunicorn container deployment | PASS |
| Linux AMD64 image compatibility | PASS |
| Private S3 artifact download | PASS |
| EC2 IAM role-based access | PASS |
| Local EC2 health endpoint | PASS |
| Container resource inspection | PASS |
| Application startup log inspection | PASS |
| Manual recovery after container termination | PASS |
| Application availability after Docker Engine restart | PASS |
| Automatic application-crash recovery | NOT VERIFIED |
| Production load capacity | NOT TESTED |


## 6. Troubleshooting and Engineering Lessons

### 6.1 Dockerfile and Dependency Errors

During local development, I encountered two issues:

1. A Dockerfile change was not initially saved before building the image.
2. I incorrectly specified a Python dependency as `gunicorn--23.0.0` instead of `gunicorn==23.0.0`.

I corrected the dependency specification, saved the Dockerfile, and rebuilt the image successfully.

**Engineering lesson:** I should validate source files and dependency declarations before troubleshooting deeper container runtime issues.

### 6.2 ARM64 and AMD64 Compatibility

My MacBook Pro uses an ARM64 processor, while the EC2 instance uses x86_64.

I resolved this architecture difference by explicitly targeting `linux/amd64` during the Docker build.

I verified the image architecture before transferring it to AWS.

**Engineering lesson:** Container portability does not eliminate processor architecture requirements. I must verify the target platform when building across different hardware architectures.

### 6.3 AWS CLI Installation on Ubuntu

I initially attempted to install the AWS CLI using:

`sudo apt install -y awscli`

The package manager returned an error indicating that no installation candidate was available.

I resolved the issue by installing the official AWS CLI v2 Linux x86_64 distribution.

I verified the installation before downloading the deployment artifact from S3.

**Engineering lesson:** Package availability depends on the operating system and configured repositories. When a package is unavailable, I should verify the supported installation method rather than repeatedly retry the same command.

### 6.4 Container Recovery Investigation

During failure testing, I observed that explicitly terminating the container with `docker kill` did not produce an automatic restart.

I manually restored the container using `docker start`.

I also attempted to terminate Gunicorn through process-level signals, but those attempts did not establish a successful application-process crash.

One attempted diagnostic command failed because the slim container image did not contain the `pgrep` utility.

I subsequently restarted Docker Engine and verified that the application remained available.

**Engineering lesson:** A configured restart policy is not equivalent to verified recovery behavior. I must distinguish between Docker-managed termination, application-process failure, and Docker daemon lifecycle events.

I also learned to avoid unnecessarily privileged diagnostic containers when a simpler, controlled validation method is available.

---

## 7. Security and Access Controls

### 7.1 Administrative Access

I used AWS Systems Manager Session Manager to access the EC2 instance.

I did not configure inbound SSH access or deploy an SSH key pair.

This reduced the administrative network exposure of the instance.

### 7.2 Network Security

I deployed the instance within the existing `sirhurryup-lab-vpc`.

I configured no inbound security group rules for the application.

I performed HTTP validation from the EC2 host using `localhost:8000`.

The Docker port mapping exposed port 8000 on the host's network interfaces, but the security group did not permit inbound connections from external clients.

### 7.3 IAM and S3 Access

I used an EC2 IAM role to retrieve the Docker image artifact from Amazon S3.

I did not configure long-lived AWS access keys on the instance.

The successful download verified effective access to the required object.

However, that successful download alone does not establish that the IAM policy was fully least-privilege. A complete policy review would be required to make that claim.

### 7.4 Container Security Considerations

I used a slim Python base image to reduce unnecessary image contents.

I also excluded local virtual environments, Git metadata, and environment files from the Docker build context through `.dockerignore`.

I identified several areas for future improvement:

- Run the application under a dedicated non-root container user.
- Scan the container image for known vulnerabilities.
- Pin the base image to a verified digest when reproducibility requires it.
- Add automated security checks to a CI/CD pipeline.
- Review IAM policies and retain appropriate access evidence.

These improvements were not implemented or verified during Project 03.

---

## 8. FinOps and Resource Management

### 8.1 Compute Selection

I selected a `t2.micro` EC2 instance for this deployment.

The instance provided sufficient capacity for the observed idle application workload while keeping the lab small.

I did not establish production capacity or sustained-load performance.

### 8.2 Cost Drivers

I identified the following potential AWS cost drivers:

| Resource | Cost Consideration |
|---|---|
| EC2 instance | Compute charges while running |
| EBS root volume | Provisioned storage charges |
| Public IPv4 address | Hourly public IPv4 charges while allocated |
| Amazon S3 | Artifact storage and applicable requests |
| Data transfer | Potential charges depending on transfer direction and usage |
| CloudWatch / Systems Manager | Potential charges for applicable usage or optional features |

I did not calculate a verified dollar cost for the project.

### 8.3 Cost-Control Decisions

I limited the deployment to one small EC2 instance.

I reused the existing VPC and subnet rather than introducing unnecessary infrastructure.

I avoided adding a load balancer, NAT gateway, or additional compute instances because the project did not require them.

After completing validation, I terminated the dedicated EC2 instance to stop ongoing instance compute charges.

---

## 9. Infrastructure Cleanup

### 9.1 EC2 Termination

After completing application testing, I exited my Systems Manager session and terminated:

`northstar-container-ec2`

Instance ID:

`i-00864b82a8e424c04`

### 9.2 Preserved Shared Infrastructure

I preserved the following existing resources:

- VPC: `sirhurryup-lab-vpc`
- Public subnet: `sirhurryup-lab-public-1a`
- Existing IAM role: `northstar-ec2-ssm-role`
- Other shared networking and account resources

I did not delete the shared VPC.

### 9.3 Remaining Cleanup Verification

The compressed Docker image artifact remains in the project S3 bucket:

`northstar-container-artifacts-24`

Before declaring complete AWS cost cleanup, I still need to:

1. Verify that the terminated instance's root EBS volume was deleted.
2. Decide whether to retain or delete the temporary S3 artifact and bucket.
3. Confirm that no project-specific billable resources remain unintentionally allocated.

I will not delete shared infrastructure as part of this cleanup.

---

## 10. Engineering Retrospective

### What Worked

I successfully built a portable Flask application, packaged it with Docker, transferred the image through private S3, and deployed it to an Ubuntu EC2 instance.

I verified the application health endpoint, reviewed operational logs, inspected resource consumption, and confirmed application availability after restarting Docker Engine.

### What I Would Improve

I would introduce automated image scanning, a non-root container user, a repeatable deployment script, and continuous application monitoring.

I would also design a controlled process-crash test that conclusively validates the configured restart policy.

### Final Engineering Assessment

Northstar Container Services met its core objectives for container packaging, cross-architecture deployment, secure artifact delivery, IAM-based access, and basic operational validation.

The project does not demonstrate production high availability, automated crash recovery, or load-tested capacity.

I documented those boundaries rather than treating configuration alone as proof of operational resilience.


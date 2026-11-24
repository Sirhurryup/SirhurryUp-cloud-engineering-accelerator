
# Project 03 — Northstar Container Services
![Northstar Container Services](assets/project-03-cover.png)

**SirhurryUp Cloud Engineering Accelerator | AWS • Docker • Python • Linux**

> Containerizing a Python application and deploying it securely to AWS EC2.

## Project Overview

Northstar Container Services is a hands-on cloud engineering project demonstrating how I packaged, deployed, and operated a Python web application using Docker and AWS.

I developed a Flask application, configured Gunicorn as its application server, built a Linux AMD64 container image from an Apple Silicon MacBook Pro, and deployed it to an Ubuntu EC2 instance.

The deployment used private Amazon S3 for image delivery, an EC2 IAM role for AWS access, and AWS Systems Manager Session Manager for administration without inbound SSH.

After deployment, I validated HTTP health responses, inspected container resource utilization, investigated failure behavior, and confirmed application availability following a Docker Engine restart.

The dedicated EC2 instance was terminated after testing to control ongoing infrastructure costs.

## Business Problem

Application deployments can become unreliable when development and production environments differ in operating system architecture, installed dependencies, or runtime configuration.

Engineering teams need a repeatable way to package applications, deliver deployment artifacts, restrict administrative access, and verify operational behavior.

Northstar addresses these challenges through containerization, controlled artifact delivery, and documented operational validation.

## Engineering Objectives

- Package a Python Flask application into a portable Docker image.
- Run the application using Gunicorn rather than Flask's development server.
- Build an AMD64-compatible image from an ARM64 development workstation.
- Transfer the deployment artifact using private Amazon S3.
- Deploy the application to an Ubuntu EC2 instance.
- Use IAM role-based access and Systems Manager Session Manager.
- Validate application health, logs, and resource consumption.
- Investigate restart-policy and recovery behavior.
- Document architecture decisions, limitations, and troubleshooting.
- Remove dedicated cloud resources while preserving shared infrastructure.

## Verified Results
![Northstar Engineering Evidence](assets/project-03-engineering-evidence.png)

| Validation | Outcome |
|---|---|
| Cross-architecture Docker build | PASS — `linux/amd64` |
| Flask application deployment | PASS — Gunicorn on port 8000 |
| Private S3 artifact retrieval | PASS |
| IAM role-based AWS access | PASS |
| EC2 health endpoint | PASS — HTTP 200 |
| Container resource inspection | PASS |
| Application availability after Docker Engine restart | PASS — HTTP 200 |
| Automatic application-crash recovery | Not conclusively verified |
| Production load testing | Not performed |

**Engineering boundary:** This project demonstrates a working single-instance container deployment, not a highly available or fully production-hardened application.

---


## Solution Architecture
![Northstar AWS Architecture](assets/project-03-architecture.png)

Northstar Container Services uses a single-instance AWS deployment architecture with private artifact delivery and IAM-based administration.

### Deployment Workflow

```text
Apple Silicon MacBook Pro (ARM64)
           |
           | Docker Buildx
           | --platform linux/amd64
           v
    Docker Image (AMD64)
           |
           | docker save + gzip
           v
    Private Amazon S3
           |
           | IAM-authorized download
           v
    AWS EC2 — Ubuntu 24.04
    Existing sirhurryup-lab-vpc
           |
           | Docker Engine
           v
    Northstar Application
    Flask + Gunicorn
    Container Port 8000
           |
           | localhost:8000/health
           v
       HTTP 200 OK
```

### Security and Administration

AWS Systems Manager Session Manager provided administrative access to the EC2 instance without inbound SSH.

The EC2 IAM role authorized retrieval of the deployment artifact from private S3 storage.

Application testing occurred locally on the EC2 host. The security group did not permit inbound application traffic.

### Architecture Decisions

| Decision | Rationale |
|---|---|
| Docker | Package the application and dependencies consistently |
| Gunicorn | Use a production-oriented Python WSGI server |
| Linux AMD64 image | Match the EC2 processor architecture |
| Private S3 artifact storage | Transfer the image without a public download endpoint |
| Existing AWS VPC | Reuse established infrastructure |
| Systems Manager | Administer EC2 without inbound SSH |
| Single t2.micro instance | Keep the learning environment small and cost-conscious |
| Docker `unless-stopped` policy | Configure restart behavior, with crash recovery still requiring validation |

### Architecture Limitations

This project intentionally does not include a load balancer, autoscaling, a container registry, or a CI/CD pipeline.

It is a validated single-instance deployment rather than a highly available production architecture.

---

## Repository Structure

```text
03-containerized-application/
├── app/
│   └── app.py
├── Dockerfile
├── requirements.txt
├── .dockerignore
├── .gitignore
├── engineering-log.md
└── README.md
```

The local Python virtual environment and compressed Docker image archive are excluded from Git using `.gitignore`.

## Engineering Documentation

For implementation details, troubleshooting, operational measurements, security decisions, and recovery-testing evidence, see the [Engineering Log](engineering-log.md).

---


## Reproducing the Deployment

### Prerequisites

- Docker with Buildx support
- An AWS account with an existing VPC and subnet
- An EC2 instance running Ubuntu with Docker installed
- AWS Systems Manager Session Manager access
- A private S3 bucket for deployment artifacts
- An EC2 IAM role with permission to retrieve the artifact

### 1. Build the Container Image

From the project directory:

```bash
docker buildx build \
  --platform linux/amd64 \
  -t northstar-flask:v2-amd64 \
  --load .
```

Verify the target architecture:

```bash
docker image inspect northstar-flask:v2-amd64 \
  --format '{{.Os}}/{{.Architecture}}'
```

Expected output:

```text
linux/amd64
```

### 2. Export and Upload the Image

Create a compressed Docker image archive:

```bash
docker save northstar-flask:v2-amd64 \
  | gzip > northstar-flask-v2-amd64.tar.gz
```

Upload the archive to a private S3 bucket using the AWS Console or an authorized AWS CLI session.

Do not commit the compressed image archive to Git.

### 3. Prepare the EC2 Instance

Launch an Ubuntu EC2 instance with an appropriate IAM role and Systems Manager access.

Install Docker:

```bash
sudo apt update
sudo apt install -y docker.io
sudo systemctl enable --now docker
```

Verify Docker:

```bash
sudo docker --version
```

Install AWS CLI v2 if it is not already available.

The EC2 IAM role must permit access to the S3 deployment artifact. Avoid configuring long-lived AWS access keys on the instance.

### 4. Retrieve and Load the Image

Replace `<YOUR-PRIVATE-BUCKET>` with the bucket used for your deployment.

```bash
aws s3 cp \
  s3://<YOUR-PRIVATE-BUCKET>/northstar-flask-v2-amd64.tar.gz \
  /tmp/northstar-flask-v2-amd64.tar.gz
```

Load the image:

```bash
gunzip -c /tmp/northstar-flask-v2-amd64.tar.gz \
  | sudo docker load
```

### 5. Start the Application

```bash
sudo docker run -d \
  --name northstar-app \
  --restart unless-stopped \
  -p 8000:8000 \
  northstar-flask:v2-amd64
```

Verify container status:

```bash
sudo docker ps
```

### 6. Validate Application Health

From the EC2 host:

```bash
curl -i http://localhost:8000/health
```

Expected response:

```text
HTTP/1.1 200 OK

{"status":"healthy"}
```

The application is tested locally on the EC2 host. Public access is not required.

## Operational Commands

| Task | Command |
|---|---|
| List running containers | `sudo docker ps` |
| Inspect application logs | `sudo docker logs northstar-app` |
| Check resource usage | `sudo docker stats --no-stream northstar-app` |
| Inspect restart policy | `sudo docker inspect northstar-app --format '{{.HostConfig.RestartPolicy.Name}}'` |
| Check application health | `curl -i http://localhost:8000/health` |
| Restart the application manually | `sudo docker restart northstar-app` |

## Future Engineering Improvements

- Run the container as a non-root user.
- Add Docker image vulnerability scanning.
- Introduce automated build and deployment pipelines.
- Use Amazon ECR for container image distribution.
- Add continuous monitoring and alerting.
- Validate automatic recovery from unexpected application crashes.
- Introduce infrastructure as code and automated configuration validation.

## Project Status

**Completed:** November 23, 2026

The application was successfully deployed and validated in AWS. The dedicated EC2 instance was terminated following testing, while shared AWS infrastructure was preserved.

**SirhurryUp Corporation — Pace and purpose.**


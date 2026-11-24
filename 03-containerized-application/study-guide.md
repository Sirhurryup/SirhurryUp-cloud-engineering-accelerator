# Project 03 — Northstar Container Services
## Engineering study guide and 20-question examination
SirhurryUp Cloud Engineering Accelerator | Pace and purpose

## 1. Mission and evidence
I built a Flask application, packaged it with Gunicorn and Docker, transferred an AMD64 image through private S3, and operated it on Ubuntu EC2 using Session Manager. My objective was reproducible deployment and operational understanding, not proof of production scalability.

My verified results: HTTP 200 from `/health`, CPU 0.04%, container memory 45.93 MiB (4.82% of 952.7 MiB), two Gunicorn workers. These were idle/light-workload observations, not load-test results. I verified availability after restarting Docker Engine, but did not establish automatic recovery from an unexpected application-process crash. I terminated the EC2 instance; S3 retention and EBS deletion still require verification.

## 2. Architecture and rationale

```text
Apple Silicon MacBook (ARM64)
  Flask source → Docker Buildx → Linux AMD64 image
  → compressed image archive → private S3
                                  ↓ IAM role: GetObject
Existing VPC → Ubuntu EC2 (AMD64) → Docker → Gunicorn → Flask
                  ↑ Session Manager       ↑ localhost:8000/health
```

I reused `sirhurryup-lab-vpc` and `sirhurryup-lab-public-1a` in us-east-1. A public subnet provides a route to an internet gateway; it does not automatically make every application reachable. My EC2 security group had no inbound rules. Outbound connectivity supported SSM, package installation and S3 access. I used a public IPv4 address in this lab; a private-subnet design would require suitable outbound connectivity or endpoints. I did not deploy a load balancer or public application endpoint.

KISS means Keep It Simple, Stupid: avoid complexity that has not earned its place. DRY means Don't Repeat Yourself: avoid duplicating knowledge or logic. Reusing suitable infrastructure is a related efficiency decision, provided isolation and lifecycle requirements permit it.

## 3. Python application and dependencies

`app/app.py`:

```python
from flask import Flask
app = Flask(__name__)

@app.route('/health')
def health():
    return {'status': 'healthy'}

@app.route('/')
def home():
    return 'Welcome to Northstar Container Services'
```

Flask maps HTTP routes to Python functions. Returning a dictionary produces a JSON response. This health endpoint proves the application can respond; it does not check a database or downstream dependency. WSGI (Web Server Gateway Interface) is the interface between Python web applications and compatible servers such as Gunicorn.

`requirements.txt`:

```text
Flask==3.1.2
gunicorn==23.0.0
```

I pinned direct dependency versions to reduce variation. This does not fully lock transitive dependencies or the base image. The incorrect syntax `gunicorn--23.0.0` caused an installation problem; `==` is the version equality specifier.

Local development workflow (reproduction commands):

```bash
cd ~/Projects/sirhurryup-cloud-engineering-accelerator/03-containerized-application
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python -m flask --app app.app run --port 5000
# In another terminal:
curl -i http://localhost:5000/health
```

A virtual environment isolates local Python packages. It is not a container and should not be committed. Flask's development server is useful for iteration, but Gunicorn provides a production-oriented WSGI process model. Two synchronous workers can handle requests independently; that alone proves neither throughput nor high availability.

## 4. Dockerfile, line by line

```dockerfile
FROM python:3.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app/ ./app/
EXPOSE 8000
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "app.app:app"]
```

- FROM selects the base image; slim reduces included packages, not all security risks.
- WORKDIR establishes the working directory for subsequent instructions and runtime.
- COPY requirements first allows dependency-layer caching when only source changes.
- RUN executes at build time. The pip flag avoids retaining its download cache.
- COPY app copies source into the image.
- EXPOSE documents the intended container port; it does not publish it.
- CMD defines the default runtime command. Exec form avoids an unnecessary shell wrapper. `app.app:app` identifies the module and Flask object.
- Binding to 0.0.0.0 inside the container permits traffic through its network interface. Host port publication is a separate decision.

An image is a layered template; a container is a runtime instance with processes and a writable layer. Containers share the host kernel rather than booting their own full guest OS. A VM has its own guest kernel. Tags are mutable labels, not immutable identities. A digest identifies image content.

`.dockerignore` excludes `.venv/`, `__pycache__/`, `*.pyc`, `.git/`, `.env`, `.DS_Store` from build context. This reduces unnecessary transfer and accidental inclusion. A future improvement is to exclude `*.tar.gz` too, because the image archive was generated inside the project directory.

## 5. Build, run, and cross-architecture delivery

```bash
docker build -t northstar-flask:v2 .
docker run -d --name northstar-local -p 8000:8000 northstar-flask:v2
curl -i http://localhost:8000/health
docker logs northstar-local
docker rm -f northstar-local

docker buildx build --platform linux/amd64 -t northstar-flask:v2-amd64 --load .
docker image inspect northstar-flask:v2-amd64 --format '{{.Os}}/{{.Architecture}}'
docker save northstar-flask:v2-amd64 | gzip > northstar-flask-v2-amd64.tar.gz
```

The local container name above is a reproduction example. ARM64 and AMD64 are different instruction-set architectures. A Linux ARM64 image is not automatically executable on an AMD64 host. Buildx targets the desired platform, potentially using emulation. `--load` imports the single-platform result into the local image store. Inspect confirmed `linux/amd64`. `docker save` preserves image layers and tags; gzip compresses the stream. `docker export` instead exports a container filesystem and is not equivalent.

I uploaded the archive through the S3 console to `northstar-container-artifacts-24`, with Block Public Access and SSE-S3 encryption. S3 was a simple artifact transport, not a container registry. ECR is a natural future improvement for versioned image distribution and scanning.

## 6. EC2 and access

I provisioned Ubuntu 24.04 LTS x86_64 on t2.micro, 8 GiB gp3 root volume, IMDSv2 required, no SSH key pair and no inbound security group rules. I reused the existing `northstar-ec2-ssm-role`. SSM means Systems Manager; Session Manager uses an agent and authenticated service connections rather than inbound SSH. It needs a functioning agent, suitable instance permissions, connectivity and authorized operator access. An instance profile supplies temporary role credentials to EC2. IMDSv2 requires a token for metadata requests; it does not replace IAM authorization.

The successful S3 download proves effective read access to the object, not that every IAM permission was least privilege. For a future audit, I would inspect the role policy and restrict S3 GetObject to the required object or prefix. ListBucket is a separate bucket-level permission and is not required for every direct object retrieval.

## 7. Linux installation and artifact retrieval

```bash
sudo apt update
sudo apt install -y docker.io
sudo systemctl enable --now docker
sudo systemctl status docker --no-pager
sudo docker --version
```

`apt update` refreshes package indexes; install retrieves packages. systemd manages services. Enable configures startup at boot; `--now` starts immediately. Docker CLI communicates with Docker Engine. Access to the Docker socket is highly privileged; I used sudo rather than granting broad socket access.

The apt installation of awscli failed because no installation candidate was available. I used the AWS CLI v2 installer instead:

```bash
sudo apt install -y curl unzip
curl -fsSL https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o /tmp/awscliv2.zip
cd /tmp
unzip -q awscliv2.zip
sudo ./aws/install
/usr/local/bin/aws --version
aws s3 cp s3://northstar-container-artifacts-24/northstar-flask-v2-amd64.tar.gz /tmp/northstar-flask-v2-amd64.tar.gz
gunzip -c /tmp/northstar-flask-v2-amd64.tar.gz | sudo docker load
sudo docker images
```

I did not configure static access keys. In a clean reproduction I would also verify the installer signature and artifact checksum. `curl -fsSL` fails on HTTP errors, suppresses progress, shows errors and follows redirects. `gunzip -c` decompresses to stdout without deleting the archive. `docker load` restores the image and tag. The loaded image showed about 212 MB disk usage and 51.6 MB content size; compressed transfer size and unpacked storage are different measurements.

## 8. Runtime operations and troubleshooting

```bash
sudo docker run -d --name northstar-app --restart unless-stopped -p 8000:8000 northstar-flask:v2-amd64
sudo docker ps
curl -i http://localhost:8000/health
sudo docker logs --tail 25 northstar-app
sudo docker stats --no-stream northstar-app
free -h
sudo docker inspect northstar-app --format 'Policy={{.HostConfig.RestartPolicy.Name}} RestartCount={{.RestartCount}} Status={{.State.Status}}'
```

`-d` detaches; `--name` creates a stable reference; `-p 8000:8000` maps host port to container port. The actual binding was not restricted to loopback, although the SG blocked inbound access. For local-only service access, a future improvement is `-p 127.0.0.1:8000:8000`. `docker ps` lists running containers; `docker ps -a` includes stopped ones. Logs show application output. Stats samples resource use; free shows host memory, with available memory more informative than free alone.

My diagnostic order: check service state, container state, logs, listening socket/port mapping, HTTP response, then network path and security controls as appropriate. A connection refusal is not the same as HTTP 500 or timeout. A running container does not guarantee a healthy application. HTTP 200 on a shallow health endpoint does not prove all dependencies work.

## 9. Recovery: configuration versus evidence

I configured `unless-stopped`. A deliberate `docker kill` resulted in exit code 137 and a stopped container with RestartCount=0. I manually started it and verified HTTP 200. Attempts to signal PID 1 from inside the container did not establish process termination; a host-side signal attempt returned permission denied. A later diagnostic attempt lacked pgrep. I cannot infer successful crash recovery from these results. PID namespaces and special PID 1 signal behavior matter; a command returning zero does not prove the intended process exited.

```bash
sudo systemctl restart docker
sudo docker inspect northstar-app --format 'RestartCount={{.RestartCount}} Status={{.State.Status}}'
curl -i http://localhost:8000/health
```

Observed: running, RestartCount=0, HTTP 200. This proves availability after the daemon restart, not uninterrupted availability or a confirmed application crash/restart. Restart policies react to container lifecycle, not merely an unhealthy HTTP endpoint. Docker health checks and restart policies are separate mechanisms.

### Future controlled experiment (not performed)

Use a disposable container to test policy behavior without privileged host access:

```bash
sudo docker run -d --name restart-test --restart on-failure:3 --entrypoint /bin/sh northstar-flask:v2-amd64 -c 'sleep 12; exit 1'
# After sufficient time, inspect and review events:
sudo docker inspect restart-test --format 'Restarts={{.RestartCount}} Status={{.State.Status}} Exit={{.State.ExitCode}}'
sudo docker events --since 5m --until "$(date -Iseconds)" --filter container=restart-test
sudo docker rm -f restart-test
```

This tests a controlled nonzero exit and a bounded restart policy, not actual Gunicorn failure or the original unless-stopped policy. For stronger evidence I would separately test the original policy in a disposable environment and record timestamps, exit codes, restart events and health probes.

## 10. Security, FinOps and reproducibility

My lab controls: no inbound SG rules, SSM access, temporary IAM role credentials, private encrypted S3, IMDSv2. Remaining improvements: non-root container user, dependency and image scanning, immutable image digest, artifact integrity verification, automated tests, CI/CD gates, deeper health checks and centralized logs. These are recommendations, not completed controls.

Cost drivers: EC2 runtime, public IPv4, EBS storage, S3 storage/requests and applicable data transfer. Stopping EC2 is not equivalent to terminating it; EBS may remain billable. I terminated the dedicated instance and preserved shared VPC resources. Verify root volume deletion in EC2 Volumes and decide whether to retain the S3 artifact. Do not delete shared resources blindly. S3 versioned objects and incomplete multipart uploads can also retain storage costs.

## 11. Git and evidence hygiene

```gitignore
.venv/
__pycache__/
*.pyc
*.tar.gz
.env
.DS_Store
```

```bash
git rev-parse --show-toplevel
git status --short --untracked-files=all
git check-ignore -v .venv/ northstar-flask-v2-amd64.tar.gz
git add .
git commit -m "Complete Project 03 - Northstar Container Services"
git push
git status
```

`git add .` stages changes under my current directory; commit includes all staged changes in the repository. Push sends commits to the remote branch. Git status is repository-wide by default. Ignore rules do not remove previously tracked files. I observed ten expected untracked project files before staging, with no virtual environment or archive. The repository, Medium article and LinkedIn post were published. The diagrams summarize evidence; they are not raw terminal captures.

## 12. Independent reconstruction checklist

Without copying the guide, I should be able to explain the business problem, write two Flask routes, pin dependencies, build a Dockerfile, test locally, target AMD64, verify image architecture, transfer the image privately, explain the EC2 role and SSM path, install Docker, load and run the image, interpret health and resource evidence, design a controlled failure test, and clean up only project-owned resources.

## 13. Examination — 20 questions

Answer aloud or on paper before reading the key. One point per question; for multi-part questions award a point only when all essential elements are correct. Suggested mastery target: 17/20, followed by independent reconstruction. This is a self-study target, not a certification score.

1. What business/engineering problem does containerization address, and what does it not guarantee?
2. What is the difference between Flask and Gunicorn? Define WSGI.
3. Why pin dependencies, and why does pinning direct dependencies not guarantee identical future builds?
4. Explain why requirements.txt is copied before application source in the Dockerfile.
5. Distinguish RUN, CMD and EXPOSE.
6. Explain the difference between an image, a container and a VM.
7. Write the Buildx command to build and load an AMD64 image from the project directory and the command to verify its platform.
8. Why are docker save and docker export not interchangeable for this deployment?
9. Explain the difference between .gitignore and .dockerignore. How do I verify an ignore rule?
10. Explain how Session Manager can work with no inbound SSH rule. Name its prerequisites.
11. How does EC2 retrieve the private S3 object without static credentials? Does successful retrieval prove least privilege?
12. What does IMDSv2 protect, and what does it not replace?
13. What is the difference between apt update and apt install, and between systemctl enable and start?
14. Write a command to start the loaded image with the original name, restart policy and port mapping. How would I restrict host publication to loopback instead?
15. The container is running but curl reports connection refused. What evidence should I collect before changing infrastructure?
16. What does the observed HTTP 200 prove? What does it not prove?
17. Docker kill produced exit code 137, RestartCount=0 and an exited container. What can I conclude? How did I restore service?
18. After restarting Docker Engine, the container was running, RestartCount=0 and HTTP 200 returned. What precise claim is supported? Design a stronger controlled restart-policy test.
19. Interpret 45.93 MiB of 952.7 MiB and 0.04% CPU. Can I claim production capacity from this?
20. After EC2 termination, what resources and costs must I check? What should I preserve, and why?

## 14. Answer key and engineering takeaways

1. Packaging code and dependencies improves repeatability across compatible environments. It does not guarantee architecture compatibility, security, availability or scalability. Validate the target environment.
2. Flask implements routes/application logic; Gunicorn serves the WSGI application using worker processes. WSGI is Web Server Gateway Interface. Separate application logic from serving concerns.
3. Pins reduce direct dependency variation; transitive dependencies, mutable base tags and build environment may still change. Use a fuller lock strategy and image digests when needed.
4. Docker can reuse the dependency installation layer if requirements remain unchanged, even when application code changes. Order layers to minimize unnecessary rebuilding.
5. RUN executes during image build; CMD sets the default runtime command; EXPOSE documents a port but does not publish it. Build-time and runtime are different phases.
6. Image: layered template. Container: runtime instance with processes and writable layer, sharing host kernel. VM: virtualized machine with its own guest kernel. Choose the isolation model intentionally.
7. `docker buildx build --platform linux/amd64 -t northstar-flask:v2-amd64 --load .` then `docker image inspect northstar-flask:v2-amd64 --format '{{.Os}}/{{.Architecture}}'`. Expected linux/amd64. Verify, don't assume.
8. Save preserves image layers and metadata/tags for docker load. Export captures a container filesystem for import and loses image history/configuration semantics. Match the artifact format to deployment needs.
9. Gitignore controls untracked Git paths; dockerignore controls build context. `git check-ignore -v .venv/ northstar-flask-v2-amd64.tar.gz` identifies matching Git rules. Neither automatically removes already tracked data.
10. SSM Agent establishes outbound service connectivity; authorized operators connect through the service. Need agent, instance role permissions, network access to required endpoints, and operator IAM permissions. No inbound SSH is necessary for this path.
11. EC2 instance profile provides temporary role credentials; CLI uses them to authorize S3 GetObject. Success establishes effective access, not minimal access. Inspect policy scope separately.
12. IMDSv2 uses session tokens for metadata access and helps mitigate certain metadata abuse paths. It does not replace least-privilege IAM, application security or network controls.
13. apt update refreshes indexes; install installs packages. enable configures boot startup; start runs now. `enable --now` combines them.
14. `sudo docker run -d --name northstar-app --restart unless-stopped -p 8000:8000 northstar-flask:v2-amd64`. Replace port argument with `-p 127.0.0.1:8000:8000` for loopback-only host publication. Container and host bind addresses are distinct.
15. Inspect `docker ps -a`, logs, port mapping (`docker port`), listening sockets (`ss -lnt`), and curl target. Check whether Gunicorn binds correctly and whether the process is alive. Investigate SG/routing only when the traffic path requires it. Do not change multiple variables blindly.
16. HTTP 200 proves the tested endpoint responded successfully at that time. It does not prove database connectivity, external reachability, sustained availability or load capacity.
17. The deliberate kill stopped the container; exit 137 is consistent with SIGKILL. No automatic restart was observed. `sudo docker start northstar-app` followed by curl restored and validated service. Do not generalize this into a claim about spontaneous crashes.
18. The application responded after the daemon restart; no uninterrupted availability or crash recovery was established. Use a disposable process that exits nonzero after a controlled delay, observe restart count and events, and test the intended policy explicitly. The future bounded on-failure experiment in section 9 is a starting point.
19. 45.93 / 952.7 × 100 ≈ 4.82%; CPU was very low at sampling time. These observations establish a baseline, not capacity. Test representative concurrent requests, latency, errors and sustained resource use before sizing production.
20. Verify EBS root deletion and any unattached project volumes, released project public IPv4/EIP if applicable, and S3 artifact/version retention. Preserve shared VPC, subnet and IAM role unless separately authorized to remove them. Termination is not a complete cost audit.

## Closing reflection

I must be able to build, explain, troubleshoot and operate cloud solutions responsibly. Configuration is not validation. Evidence is stronger than confidence.

Pace and purpose. BTM — Break the Mold.

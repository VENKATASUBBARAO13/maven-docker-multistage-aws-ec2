# Maven & Docker Multi-Stage Deployment on AWS EC2

![Maven](https://img.shields.io/badge/Apache%20Maven-Build%20Automation-C71A36) ![Docker](https://img.shields.io/badge/Docker-Multi--Stage%20Builds-2496ED) ![AWS](https://img.shields.io/badge/AWS-EC2%20%7C%20RDS-FF9900) ![Java](https://img.shields.io/badge/Java-11-orange) ![Python](https://img.shields.io/badge/Python-Streamlit-3776AB)

Hands-on DevOps practice combining **Maven for Java builds**, **Docker multi-stage image creation**, and **AWS EC2 + Amazon RDS (MySQL)** to deploy a student management application. The application code is adapted from an existing project; this repository focuses on reproducing the build and deployment process.

> **Sources and scope:** This repository combines two existing learning resources: [Maven / Spring Boot AWS deployment](https://github.com/VENKATASUBBARAO13/maven-springboot-aws-deployment) and [Java Spring Boot application + Dockerfiles](https://github.com/VENKATASUBBARAO13/Java-springboot-project). It does not claim the original application was built from scratch. The standalone Maven practice project and Spring Boot backend have *different* Maven POM files; they must remain separate.

## 1. Architecture

```mermaid
flowchart TB
  U[Browser] -->|EC2 public IP:82| F[Streamlit frontend container\nport 8501]
  subgraph E[AWS EC2 host: Docker]
    F -->|Docker network: backend-app:8084| B[Spring Boot backend container\nport 8084]
    B -. Java backend built with Maven .-> M[Multi-stage Docker build]
  end
  B -->|MySQL TCP 3306| DB[(Amazon RDS MySQL)]
  S[GitHub application source] --> M
```

**Build flow:** Git source → Maven clean/package → Spring Boot JAR → multi-stage Docker image → Docker containers on EC2 → RDS MySQL. Docker's build stage *also* runs Maven to package the backend; the final runtime image contains the application and its Java runtime, not the Maven build tool.

## 2. Project structure

```text
maven-docker-multistage-aws-ec2/
├── backend/                  # Spring Boot source, POM & multi-stage Dockerfile
│   ├── Dockerfile
│   ├── .dockerignore
│   ├── pom.xml               # Java 11 / Spring Boot 2.7.17
│   └── src/
├── frontend/                 # Streamlit UI & Dockerfile
│   ├── Dockerfile
│   ├── .dockerignore
│   ├── app.py
│   └── requirements.txt
├── maven-practice/           # Separate learning example (Java 17, different POM)
│   ├── pom.xml
│   └── src/
├── scripts/
│   └── import-sources.sh    # Import only application source, not secrets/build output
├── screenshots/             # Add redacted evidence from your practice
├── .env.example             # Safe configuration template
├── .gitignore
├── compose.yaml             # Optional Compose deployment
└── README.md
```

The downloadable starter archive contains the Dockerfiles, scripts, configuration templates, and this README. **Before building**, run the import script to populate `backend/`, `frontend/`, and `maven-practice/` from the two existing repositories. The script preserves the Dockerfiles provided here and overwrites the imported Spring Boot properties with an environment-variable-based configuration.

## 3. Prerequisites

- An **Amazon EC2 Linux instance** (the original lab used Amazon Linux 2023) with network access to Amazon RDS; enough RAM/disk for Maven and Docker image builds.
- A **MySQL Amazon RDS instance** in a reachable VPC, with a `datastore` schema and a database user granted appropriate access.
- AWS security group rules: SSH **22 only from your own IP** (or use SSM); TCP **82 from your trusted client IP** to access Streamlit; RDS **3306 only from the EC2 security group**. Backend port 81 will bind to the EC2 loopback interface, so it need not be publicly exposed.
- Git, Docker Engine and the Docker Compose plugin; Maven and JDK 11 on the host **only** if you also want to run Maven outside Docker.
- A user with permission to run Docker. Never paste live RDS passwords into source files, screenshots, commits, or Dockerfiles.

## 4. Step-by-step: complete deployment on EC2

### Step 1 — Create and secure Amazon RDS MySQL

In **AWS Console → RDS → Create database**, choose MySQL and a suitable lab instance. Put the RDS instance in the same VPC (or a routable VPC) as EC2, prefer **public access: No**, and configure its security group for **TCP 3306 from the EC2 security group only**. Record the RDS **endpoint DNS name**, username, and password. Create a database named `datastore` using an SQL client with appropriate administrative permission. If the schema does not exist, the app's `createDatabaseIfNotExist` parameter requires the database user to have sufficient creation rights.

### Step 2 — Launch an EC2 instance

Create an Amazon Linux 2023 EC2 instance. Assign a security group allowing TCP **82** from your trusted public IP; use EC2 Instance Connect, SSM, or SSH as appropriate. Ensure EC2 can reach RDS on TCP 3306, and the EC2 host can retrieve container images and Maven dependencies (through an Internet Gateway, NAT, or applicable egress configuration).

### Step 3 — Install Git and Docker

```bash
sudo dnf update -y
sudo dnf install -y git docker
sudo systemctl enable --now docker
sudo docker --version
sudo git --version
```

Docker Compose is **optional**. If `docker compose version` succeeds, you can use the Compose deployment in Step 11. Otherwise use the individual `docker run` commands in Steps 8–9. The commands below use `sudo docker` to avoid any requirement to change group membership.

### Step 4 — Download the combined repository

After creating the new GitHub repository and pushing the starter files, clone it on EC2:

```bash
git clone https://github.com/VENKATASUBBARAO13/maven-docker-multistage-aws-ec2.git
cd maven-docker-multistage-aws-ec2
```

Before its first push, you can instead copy the downloaded starter ZIP to EC2 and unzip it there. **Do not use the repository clone command until you've actually created and pushed the repository.**

### Step 5 — Import the relevant code from both existing repositories

```bash
bash scripts/import-sources.sh
```

This script clones both existing repositories into a temporary directory. It copies the Spring Boot `backend/src` and `backend/pom.xml`, the Streamlit `frontend/app.py` and `frontend/requirements.txt`, and the **separate** `maven-practice/pom.xml` plus source code. It excludes `.git`, `.history`, `target`, `logs`, `.env`, and legacy configuration examples. It rewrites backend application properties so credentials must be supplied at runtime instead of falling back to hardcoded values.

Review the imported Java and Python source before committing. If you adjust the import script, never introduce unreviewed credentials, build output, or old `.env` files into Git.

### Step 6 — Configure database variables locally (not in Git)

```bash
cp .env.example .env
vi .env
```

Replace the placeholders with **your own RDS endpoint, database user, and password**. Use the endpoint hostname only (without `jdbc:mysql://` or `:3306`). The `.env` file is ignored by Git. For example:

```dotenv
MYSQL_HOST=your-rds-endpoint.region.rds.amazonaws.com
MYSQL_DATABASE=datastore
MYSQL_USERNAME=your_db_user
MYSQL_PASSWORD=your_db_password
```

Because your password may contain spaces, quotes, or `#`, review Docker's env-file parsing behavior; using Compose may require escaping `$` as `$$`. Do not commit actual secrets. For production, use AWS Secrets Manager or another approved secret mechanism rather than storing credentials in local plaintext files.

### Step 7 — Maven build practice (optional host-side)

The **actual web application** must be built from `backend/pom.xml`, not the standalone `maven-practice/pom.xml`. On EC2, if JDK 11 and Maven are installed, you can run:

```bash
cd backend
mvn --version
mvn clean
mvn compile
mvn test
mvn package
ls -lh target/*.jar
cd ..
```

The original backend's Maven coordinates are `com.datastore:datastore:0.0.7`, Spring Boot `2.7.17`, Java target `11`. Tests may require a reachable database; investigate failures rather than blindly skipping tests. For hands-on Maven practice in the *separate* sample project, explore `maven-practice/` independently (the sample uses Java 17 and may need the corresponding JDK).

**Important:** You do **not** need Maven installed on the host to build the backend Docker image. Stage 1 of its Dockerfile includes Maven and runs `mvn clean package -Dspring.profiles.active=build -DskipTests`. This skips tests during the image build; run your tests separately if you want a verified test run.

### Step 8 — Build the backend Docker image and launch the container

First create a Docker bridge network so the containers can resolve one another by name:

```bash
sudo docker network create appnet
```

If `appnet` already exists, continue to the next command. From the root of the new combined repository:

```bash
sudo docker build -t student-backend:latest ./backend
sudo docker images
sudo docker run -d \
  --name backend-app \
  --network appnet \
  --env-file .env \
  -e LOG_FILE_PATH=/tmp/datastore.log \
  -p 127.0.0.1:81:8084 \
  student-backend:latest
```

- `81` = **EC2 host port**, accessible on the EC2 host only in this secure example.
- `8084` = **Spring Boot container port** as declared in the application's original `application.properties` and Dockerfile.
- `--env-file .env` supplies database configuration without embedding credentials in the image.

**Do not use `-p 81:8080` for this application unless you've explicitly changed Spring Boot to listen on port 8080.** The original backend listens on port `8084`.

Check startup and health:

```bash
sudo docker ps
sudo docker logs --tail 100 backend-app
curl -i http://127.0.0.1:81/actuator/health
curl -i http://127.0.0.1:81/student/all
```

`/actuator/health` can report a failure if RDS connectivity is missing; check security groups, credentials, schema and application logs first.

### Step 9 — Build and run the Streamlit frontend

```bash
sudo docker build -t student-frontend:latest ./frontend
sudo docker run -d \
  --name frontend-app \
  --network appnet \
  -e API_URL=http://backend-app:8084 \
  -p 82:8501 \
  student-frontend:latest
sudo docker ps
sudo docker logs --tail 100 frontend-app
```

- `82` = **EC2 host port**, used by your browser.
- `8501` = **Streamlit container port**.
- `backend-app:8084` = backend's address on the custom Docker network; this works because both containers joined `appnet`.

**Note:** The original frontend Dockerfile hardcoded a private EC2 address. The new Dockerfile intentionally leaves `API_URL` to the runtime so it works in a new EC2 instance and across redeployments.

### Step 10 — Access and verify the application

Open in your browser:

```text
http://YOUR_EC2_PUBLIC_IP:82
```

In the Student Management UI, add a student, submit the form, open **View All Students**, and confirm the record appears. This tests basic write/read functionality through Streamlit → Spring Boot → RDS.

If you cannot access the page: verify EC2 security group inbound TCP 82 (from your trusted IP), the EC2 public IP, `sudo docker ps`, `sudo docker logs frontend-app`, and the backend logs. If submission fails, check that the `API_URL` environment variable points to `http://backend-app:8084`, and check connectivity to RDS.

### Step 11 — Optional: deploy with Docker Compose instead

Only choose this approach after stopping and removing the containers created manually in Steps 8 and 9, otherwise ports and container names will conflict:

```bash
sudo docker rm -f frontend-app backend-app
sudo docker compose up -d --build
sudo docker compose ps
sudo docker compose logs --tail 100
```

`compose.yaml` sets up the same frontend/backend services and Docker network, using `MYSQL_*` variables from `.env`. **Compose `depends_on` does not guarantee a ready database or healthy backend**, so verify service logs and health before testing the UI.

### Step 12 — Useful verification, debugging, and cleanup commands

```bash
sudo docker ps -a
sudo docker images
sudo docker inspect backend-app
sudo docker logs -f backend-app
sudo docker network inspect appnet
sudo docker exec -it backend-app sh
sudo docker stop frontend-app backend-app
sudo docker rm frontend-app backend-app
```

If you used Compose, stop the stack with `sudo docker compose down`. These cleanup commands do **not** delete the RDS database, the EC2 instance, or other AWS resources; shut down unneeded AWS resources separately to avoid costs.

## 5. Why use Docker multi-stage builds?

The backend Dockerfile has **two stages**:

1. **Builder:** `maven:3.9.9-amazoncorretto-11` downloads dependencies and packages the Spring Boot JAR.
2. **Runtime:** `amazoncorretto:11-alpine-jdk` receives the JAR and starts the application with `java -jar app.jar`.

This keeps Maven and the full source tree out of the final runtime stage. It commonly reduces image size and removes unnecessary build tools, but this project has **not measured a before/after image size reduction**. The image is not automatically production-hardened merely because it is multi-stage.

## 6. Actual hands-on evidence

My earlier lab screenshots showed Docker installations, Maven / Docker build commands, frontend/backend Dockerfiles and container starts, the browser-accessible student registration screen, and a populated student directory. Add **redacted** screenshots in `screenshots/` and link them here when ready. Do not upload public IPs, passwords, AWS account IDs, access tokens, database endpoints, or application records that expose personal information.

Suggested filenames:

```text
screenshots/
  01-ec2-docker-installation.png
  02-maven-build.png
  03-backend-dockerfile.png
  04-backend-container.png
  05-frontend-dockerfile.png
  06-frontend-container.png
  07-student-registration.png
  08-student-directory.png
```

## 7. Troubleshooting

| Problem | Check |
| --- | --- |
| `docker: command not found` | Install Docker and start the service |
| Permission denied on Docker socket | Use `sudo docker` or carefully configure group access |
| Maven build fails | Java 11 compatibility, dependencies, compilation, tests and database access |
| Build context error | Run the Docker build from the root with `./backend` or `./frontend` |
| Backend container exits | `docker logs backend-app`; Spring Boot config and RDS connectivity |
| RDS connection timed out | VPC routing, RDS SG from EC2 SG, port 3306, RDS endpoint |
| `Access denied for user` | MySQL username/password/grants |
| App fails to start due to logging | Confirm `LOG_FILE_PATH=/tmp/datastore.log` |
| UI loads but can't add students | Frontend `API_URL`, backend health and DB access |
| Browser times out | EC2 public IP, inbound TCP 82, `docker ps`, frontend logs |
| `port is already allocated` | Stop old containers or change host ports |

## 8. Security and improvement notes

- Existing source repositories contain **example passwords and fixed addresses**, including commented Dockerfile configuration, a Compose env file and Spring Boot default properties. **Never blindly copy those files into a public combined repository.** This package intentionally replaces the sensitive settings with runtime environment variables.
- The original Dockerfile skips tests when building the image; run tests separately before treating the build as verified.
- Consider a non-root user, health checks, pinned image digests, private network routing, managed secrets, and CI/CD for production-oriented deployments.
- Don't expose RDS publicly or grant inbound database access from `0.0.0.0/0`.
- This is a reproducible **learning/lab deployment guide**; the steps have been reviewed against the source configuration, but are not claimed to have been end-to-end executed in the current environment.

## Source repositories

- **Maven and AWS practice:** https://github.com/VENKATASUBBARAO13/maven-springboot-aws-deployment
- **Java Spring Boot application and Dockerfiles:** https://github.com/VENKATASUBBARAO13/Java-springboot-project

---

*Documented as part of my DevOps hands-on learning journey: Maven · Docker · AWS EC2 · RDS MySQL.*

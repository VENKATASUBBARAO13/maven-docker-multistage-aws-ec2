#!/usr/bin/env bash
set -euo pipefail

# Run from the downloaded starter repository root with:
#   bash scripts/import-sources.sh
# Imports only relevant code from BOTH existing GitHub repos; excludes old secrets.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo '[1/5] Download existing repositories...'
git clone --quiet --depth 1 https://github.com/VENKATASUBBARAO13/Java-springboot-project.git "$TMP/application"
git clone --quiet --depth 1 https://github.com/VENKATASUBBARAO13/maven-springboot-aws-deployment.git "$TMP/maven-lab"

mkdir -p "$ROOT/backend/src/main/resources" "$ROOT/frontend" "$ROOT/maven-practice"
echo '[2/5] Import Spring Boot source and Maven POM...'
cp "$TMP/application/backend/pom.xml" "$ROOT/backend/pom.xml"
cp -R "$TMP/application/backend/src" "$ROOT/backend/"

# Never keep the original properties: they contain password/default endpoint examples.
cat > "$ROOT/backend/src/main/resources/application.properties" <<'PROPERTIES'
server.port=8084
spring.datasource.url=jdbc:mysql://${MYSQL_HOST}:3306/${MYSQL_DATABASE:datastore}?createDatabaseIfNotExist=true
spring.datasource.username=${MYSQL_USERNAME}
spring.datasource.password=${MYSQL_PASSWORD}
spring.datasource.driver-class-name=com.mysql.cj.jdbc.Driver
spring.jpa.hibernate.ddl-auto=update
spring.jpa.properties.hibernate.dialect=org.hibernate.dialect.MySQL8Dialect
logging.file.name=${LOG_FILE_PATH:/tmp/datastore.log}
management.endpoints.web.exposure.include=health
management.health.db.enabled=true
management.metrics.export.cloudwatch.enabled=false
PROPERTIES

echo '[3/5] Import Streamlit frontend (without its hardcoded network settings)...'
cp "$TMP/application/frontend/app.py" "$ROOT/frontend/app.py"
cp "$TMP/application/frontend/requirements.txt" "$ROOT/frontend/requirements.txt"

echo '[4/5] Import standalone Maven learning project separately...'
cp "$TMP/maven-lab/pom.xml" "$ROOT/maven-practice/pom.xml"
if [[ -d "$TMP/maven-lab/src" ]]; then
  cp -R "$TMP/maven-lab/src" "$ROOT/maven-practice/"
fi
# Remove build outputs and editor history, if imported under any of these trees.
find "$ROOT/backend" "$ROOT/frontend" "$ROOT/maven-practice" -type d \( -name target -o -name .history -o -name .git -o -name logs -o -name __pycache__ \) -prune -exec rm -rf '{}' +

echo '[5/5] Source import complete.'
echo 'IMPORTANT: Inspect imported source for secrets and personal information before git add / commit.'
echo 'Do not accidentally copy .env, old compose files, or hardcoded Dockerfiles from upstream.'

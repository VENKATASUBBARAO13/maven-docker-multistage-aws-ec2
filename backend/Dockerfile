# Stage 1: compile and package the existing Spring Boot backend with Maven
FROM maven:3.9.9-amazoncorretto-11 AS builder
WORKDIR /app
COPY pom.xml .
COPY src ./src
# Matches the original lab; tests are deliberately skipped in this Docker build.
RUN mvn clean package -Dspring.profiles.active=build -DskipTests

# Stage 2: run the resulting JAR without Maven/build dependencies
FROM amazoncorretto:11-alpine-jdk
WORKDIR /app
COPY --from=builder /app/target/datastore-0.0.7.jar app.jar
EXPOSE 8084
CMD ["java", "-jar", "app.jar"]

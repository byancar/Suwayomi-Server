FROM eclipse-temurin:21-jre-jammy
ARG WEBVIEW=false
RUN apt-get update && apt-get install -y --no-install-recommends curl fontconfig fonts-dejavu-core \
    && if [ "$WEBVIEW" = true ]; then apt-get install -y --no-install-recommends xvfb xauth libgtk-3-0 libnss3 libasound2 libgbm1 libxtst6 libxss1; fi \
    && rm -rf /var/lib/apt/lists/*
RUN mkdir -p /data && chown 1000:1000 /data
COPY server/build/Suwayomi-Server-*.jar /opt/server.jar
COPY orangepi/start.sh /opt/start.sh
ENV HOME=/data WEBVIEW=$WEBVIEW
WORKDIR /data
USER 1000:1000
EXPOSE 4567
HEALTHCHECK --interval=30s --timeout=5s --start-period=90s --retries=3 CMD curl -fsS http://127.0.0.1:4567/health || exit 1
ENTRYPOINT ["sh", "/opt/start.sh"]

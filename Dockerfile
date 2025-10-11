FROM scratch
ARG TARGETPLATFORM

WORKDIR /app

COPY $TARGETPLATFORM/release-sample /app
COPY data/config.yaml /app/data

ENTRYPOINT ["/app/release-sample"]

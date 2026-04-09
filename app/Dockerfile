# Stage 1: Build
FROM golang:1.24-alpine AS builder

WORKDIR /build

COPY go.mod ./
COPY main.go ./

RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o simpletimeservice .

# Stage 2: Run
FROM gcr.io/distroless/static-debian12:nonroot

COPY --from=builder /build/simpletimeservice /simpletimeservice

EXPOSE 8080

ENTRYPOINT ["/simpletimeservice"]

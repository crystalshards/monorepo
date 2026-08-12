# Build stage
FROM crystallang/crystal:1.17.1-alpine AS builder

WORKDIR /app

# Copy dependency files
COPY shard.yml shard.lock ./

# Install dependencies
RUN shards install --production

# Apply Avram nilability fix
RUN apk add --no-cache patch
COPY patches/avram-nilable-fix.patch /tmp/
RUN cd lib/avram && patch -p1 < /tmp/avram-nilable-fix.patch

# Copy source code
COPY . .

# Build the server and the migration entrypoint.
#
# The migrator is a second binary and it is not optional: the crystalbits-migrate Cloud Run
# Job runs `./migrate`, and this runtime stage carries no Crystal toolchain and no
# lucky CLI. src/migrate.cr requires db/migrations/** at compile time, so the
# migrations are linked into the binary rather than read from disk, and it requires
# only the database config, so the Job needs only DATABASE_URL.
#
# Deliberately not tasks.cr: that loads the entire app, every config/ file runs at
# load time, and each one raises without its own production variable. It also cannot
# be named `-o tasks`, which silently collides with the app's own tasks/ directory
# and ships a directory where a binary should be.
#
# Built without --release for much faster builds. Enable --release once the
# Cloud Run cold start profile justifies the build time.
RUN crystal build src/crystalbits.cr --no-debug -o crystalbits && \
    crystal build src/migrate.cr --no-debug -o migrate

# Pre-compress the static assets.
#
# src/app_server.cr already runs Lucky::StaticCompressionHandler ahead of the
# static file handler, but nothing ever wrote the .gz files it looks for, so it
# has never served one. Lighthouse measured the result against the live sites:
# the HTML arrives gzipped, every stylesheet arrives whole, and crystaldocs shipped
# 53,159 bytes of CSS uncompressed on each cold load.
#
# Generated here, from the assets as they ship, and never regenerated afterwards:
# the handler picks the .gz purely on existence and does not compare timestamps,
# so a .gz that outlives an edit to its source would serve stale bytes forever.
# -k keeps the original for clients that do not accept gzip.
RUN find ./public -type f \( -name '*.css' -o -name '*.js' -o -name '*.svg' -o -name '*.json' \) \
      -exec gzip -9 -k -f {} + && \
    test -s ./public/css/app.css.gz

# Runtime stage
#
# Pinned to the Alpine release the builder image ships (crystallang/crystal:1.17.1-alpine
# is Alpine 3.20.7). The binaries are dynamically linked, so a floating alpine:latest can
# drift ahead of the musl and library sonames they were built against and fail at exec
# time rather than at build time.
FROM alpine:3.20

WORKDIR /app

# Install runtime dependencies for non-static builds
RUN apk add --no-cache \
    libgcc \
    libstdc++ \
    libc6-compat \
    pcre2 \
    gc \
    libevent \
    yaml \
    libxml2 \
    openssl \
    gmp

# Create non-root user
RUN addgroup -g 1000 appuser && \
    adduser -D -u 1000 -G appuser appuser && \
    chown -R appuser:appuser /app

# Copy the compiled binaries with proper ownership
COPY --from=builder --chown=1000:1000 /app/crystalbits ./crystalbits
COPY --from=builder --chown=1000:1000 /app/migrate ./migrate

# Static assets. Lucky serves these from the relative path ./public at runtime
# (see Lucky::StaticFileHandler in src/app_server.cr), so omitting them makes every
# stylesheet and script 404 while the app itself looks healthy.
COPY --from=builder --chown=1000:1000 /app/public ./public

# Make both executable and prove each is a file rather than a directory. Shipping
# tasks/ in place of the task runner was a real defect here and it stayed invisible
# until the container tried to exec it.
RUN chmod +x ./crystalbits ./migrate && \
    test -x ./crystalbits && test ! -d ./crystalbits && \
    test -x ./migrate && test ! -d ./migrate

# Switch to non-root user
USER 1000

# Documentation only. Cloud Run injects PORT and config/server.cr binds to it.
EXPOSE 3000

# Exec form, so the server is PID 1 and receives Cloud Run's SIGTERM directly on
# scale-in. A shell form CMD leaves /bin/sh as PID 1, which does not forward signals,
# and the container is then killed rather than drained.
CMD ["./crystalbits"]

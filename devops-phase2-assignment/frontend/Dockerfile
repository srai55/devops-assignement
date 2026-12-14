# ---- Stage 1: build the page. ----
FROM node:22-alpine AS build
WORKDIR /build
COPY build.js .
COPY src ./src
RUN node build.js

# ---- Stage 2: run. Only the built files and the server, not the sources. ----
FROM node:22-alpine
WORKDIR /app
COPY --from=build /build/dist ./dist
COPY server.js .
# The node image already has a non-root user called "node".
USER node
EXPOSE 3000
HEALTHCHECK --interval=10s --timeout=3s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3000/health || exit 1
CMD ["node", "server.js"]

# Backend Kyora (Deno).
FROM denoland/deno:2.1.4
WORKDIR /app
COPY backend/server/ ./
RUN deno cache index.ts
USER deno
EXPOSE 8787
CMD ["deno", "run", "--allow-net", "--allow-env", "index.ts"]

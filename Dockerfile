FROM node:20-bookworm-slim

ENV MEDUSA_WORKER_MODE=shared \
    PORT=9000 \
    COREPACK_ENABLE_STRICT=0

RUN apt-get update && apt-get install -y --no-install-recommends \
    postgresql-client \
    ca-certificates \
    python3 \
    make \
    g++ \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app

RUN corepack enable

COPY package.json yarn.lock .yarnrc.yml ./
COPY patches ./patches
RUN yarn install --verbose || (echo "=== YARN FAILED ===" && exit 1)

COPY . .

RUN NODE_ENV=production yarn build

ENV NODE_ENV=production

EXPOSE 9000

CMD ["yarn", "start"]

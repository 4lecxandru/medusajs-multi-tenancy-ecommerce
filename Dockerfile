FROM node:20-bookworm-slim

ENV MEDUSA_WORKER_MODE=shared \
    PORT=9000

WORKDIR /app

# Yarn Berry is pinned by the repository's yarn.lock metadata.
RUN corepack enable

# Install first so Docker can reuse the dependency layer when source changes.
COPY package.json yarn.lock .yarnrc.yml ./
COPY patches ./patches
RUN yarn install --immutable

COPY . .

# Build the Medusa server and admin bundle.
RUN NODE_ENV=production yarn build

ENV NODE_ENV=production

EXPOSE 9000

CMD ["yarn", "start"]

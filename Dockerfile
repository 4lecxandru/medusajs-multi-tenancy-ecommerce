FROM node:20-bookworm-slim

WORKDIR /app

RUN corepack enable \
    && corepack prepare yarn@4.9.2 --activate

ENV MEDUSA_WORKER_MODE=shared \
    PORT=9000

COPY package.json yarn.lock .yarnrc.yml ./
COPY patches ./patches

RUN yarn install --immutable

COPY . .

RUN NODE_ENV=production yarn build

ENV NODE_ENV=production

EXPOSE 9000

CMD ["yarn", "start"]

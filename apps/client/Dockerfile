FROM node:24-alpine AS build
WORKDIR /src
COPY package*.json ./
COPY packages/ui/package.json packages/ui/
COPY apps/client/package.json apps/client/
RUN npm ci
COPY packages/ui packages/ui
COPY apps/client apps/client
RUN npm run client:build

FROM nginxinc/nginx-unprivileged:stable-alpine
COPY apps/client/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /src/apps/client/dist /usr/share/nginx/html

FROM node:24-alpine AS build
WORKDIR /src
COPY package*.json ./
COPY packages/ui/package.json packages/ui/
COPY apps/jamos/package.json apps/jamos/
RUN npm ci
COPY packages/ui packages/ui
COPY apps/jamos apps/jamos
RUN npm run jamos:build

FROM nginxinc/nginx-unprivileged:stable-alpine
COPY apps/jamos/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /src/apps/jamos/dist /usr/share/nginx/html

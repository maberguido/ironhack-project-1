FROM node:22

WORKDIR /usr/local/app
COPY package-lock.json package.json ./
RUN npm ci

COPY . .
EXPOSE 4000
CMD ["node", "server.js"]
FROM node:22-alpine
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY src src
RUN mkdir data && chown node data
USER node
ENV HOST=0.0.0.0
VOLUME /app/data
EXPOSE 5280
HEALTHCHECK CMD wget -qO- http://127.0.0.1:5280/health || exit 1
CMD ["npm", "start"]

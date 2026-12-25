import { configuredApp } from './config.mjs';

const port = Number(process.env.PORT ?? 8080);
configuredApp(process.env).listen(port, () => {
  console.log(`Link-reputation server listening on port ${port}`);
});

import { INestApplication, ValidationPipe } from '@nestjs/common';

/** Settings shared by main.ts and the HTTP tests. */
export function setupApp(app: INestApplication): void {
  app.useGlobalPipes(new ValidationPipe({ whitelist: true }));
}

import { INestApplication, ValidationPipe } from '@nestjs/common';
import { measureRequests } from './metrics';

/** Settings shared by main.ts and the HTTP tests. */
export function setupApp(app: INestApplication): void {
  app.use(measureRequests);
  app.useGlobalPipes(new ValidationPipe({ whitelist: true }));
}

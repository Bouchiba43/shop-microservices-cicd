import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { measureRequests } from './metrics';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);
  // Close connections and stop at once when Docker stops the container.
  app.enableShutdownHooks();
  app.use(measureRequests);
  await app.listen(process.env.PORT ?? 3005);
  console.log(
    'query-service running on port 3005 — GraphQL playground at /graphql',
  );
}

void bootstrap();

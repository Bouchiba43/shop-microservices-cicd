import { NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { AppModule } from './app.module';
import { setupApp } from './app.setup';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);
  // Close connections and stop at once when Docker stops the container.
  app.enableShutdownHooks();
  setupApp(app);

  const config = new DocumentBuilder()
    .setTitle('Catalog Service')
    .setDescription('Product catalog REST API')
    .setVersion('1.0')
    .build();
  SwaggerModule.setup('api', app, SwaggerModule.createDocument(app, config));

  await app.listen(process.env.PORT ?? 3001);
  console.log('catalog-service running on port 3001 — Swagger at /api');
}
void bootstrap();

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
    .setTitle('Order Service')
    .setDescription('Order management REST API')
    .setVersion('1.0')
    .build();
  SwaggerModule.setup('api', app, SwaggerModule.createDocument(app, config));

  await app.listen(process.env.PORT ?? 3002);
  console.log('order-service running on port 3002 — Swagger at /api');
}

void bootstrap();

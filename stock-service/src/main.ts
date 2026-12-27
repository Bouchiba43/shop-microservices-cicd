import { NestFactory } from '@nestjs/core';
import { MicroserviceOptions, Transport } from '@nestjs/microservices';
import { join } from 'path';
import { AppModule } from './app.module';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);
  // Close connections and stop at once when Docker stops the container.
  app.enableShutdownHooks();
  app.connectMicroservice<MicroserviceOptions>({
    transport: Transport.GRPC,
    options: {
      package: 'stock',
      protoPath: join(__dirname, '../../proto/stock.proto'),
      url: '0.0.0.0:5001',
    },
  });

  await app.startAllMicroservices();
  await app.listen(process.env.PORT ?? 3003);
  console.log('stock-service: gRPC on port 5001, /health on port 3003');
}

void bootstrap();

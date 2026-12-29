import { NestFactory } from '@nestjs/core';
import { MicroserviceOptions, Transport } from '@nestjs/microservices';
import { AppModule } from './app.module';
import { HealthController } from './health.controller';

async function bootstrap() {
  process.env.KAFKAJS_NO_PARTITIONER_WARNING = '1';
  const app = await NestFactory.create(AppModule);
  // Close connections and stop at once when Docker stops the container.
  app.enableShutdownHooks();
  const kafka = app.connectMicroservice<MicroserviceOptions>({
    transport: Transport.KAFKA,
    options: {
      client: {
        clientId: 'notification-service',
        brokers: [process.env.KAFKA_BROKER ?? 'localhost:9092'],
        // A new Kafka can need more time than the default 10 seconds before it
        // accepts consumer groups. After its last try, KafkaJS stops for good.
        // These values keep trying for about one minute.
        retry: { retries: 15, maxRetryTime: 5000 },
      },
      consumer: {
        groupId: 'notification-service-group',
      },
      // On its first start the group has no saved position. Without this it
      // begins after the latest message and misses orders placed meanwhile.
      subscribe: {
        fromBeginning: true,
      },
    },
  });

  const health = app.get(HealthController);
  kafka.status.subscribe((status: string) => health.setKafkaStatus(status));

  await app.startAllMicroservices();
  await app.listen(process.env.PORT ?? 3004);
  console.log(
    'notification-service: Kafka consumer started, /health on port 3004',
  );
}

void bootstrap();

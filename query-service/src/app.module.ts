import { HttpModule } from '@nestjs/axios';
import { ApolloDriver, ApolloDriverConfig } from '@nestjs/apollo';
import { Module } from '@nestjs/common';
import { GraphQLModule } from '@nestjs/graphql';
import { OrdersModule } from './orders/orders.module';
import { ProductsModule } from './products/products.module';
import { HealthController } from './health.controller';
import { MetricsController } from './metrics';

@Module({
  imports: [
    HttpModule,
    GraphQLModule.forRoot<ApolloDriverConfig>({
      driver: ApolloDriver,
      autoSchemaFile: true,
      playground: true,
    }),
    ProductsModule,
    OrdersModule,
  ],
  controllers: [HealthController, MetricsController],
})
export class AppModule {}

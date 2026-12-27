import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { ProductStock } from './product-stock.entity';
import { StockController } from './stock.controller';
import { StockStore } from './stock.store';

@Module({
  imports: [TypeOrmModule.forFeature([ProductStock])],
  controllers: [StockController],
  providers: [StockStore],
})
export class StockModule {}

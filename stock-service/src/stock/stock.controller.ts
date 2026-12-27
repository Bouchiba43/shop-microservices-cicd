import { Controller } from '@nestjs/common';
import { GrpcMethod } from '@nestjs/microservices';
import { StockRequest, StockResponse } from './stock.interface';
import { StockStore } from './stock.store';

@Controller()
export class StockController {
  constructor(private readonly store: StockStore) {}

  @GrpcMethod('StockService', 'CheckAndReserve')
  async checkAndReserve(data: StockRequest): Promise<StockResponse> {
    const productId = Number(data.productId);
    const quantity = Number(data.quantity);

    // A negative quantity would add stock instead of taking it.
    if (!Number.isInteger(quantity) || quantity <= 0) {
      return {
        available: false,
        message: 'Quantity must be a positive integer',
      };
    }

    if (await this.store.reserve(productId, quantity)) {
      return {
        available: true,
        message: `Reserved ${quantity} unit(s) of product ${productId}`,
      };
    }

    const current = await this.store.getStock(productId);
    if (current === null) {
      return { available: false, message: `Product ${productId} not found` };
    }
    return {
      available: false,
      message: `Insufficient stock for product ${productId}: requested ${quantity}, available ${current}`,
    };
  }
}

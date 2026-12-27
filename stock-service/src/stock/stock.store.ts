import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { ProductStock } from './product-stock.entity';

@Injectable()
export class StockStore {
  constructor(
    @InjectRepository(ProductStock)
    private readonly repo: Repository<ProductStock>,
  ) {}

  /** Units in stock, or null when the product does not exist. */
  async getStock(productId: number): Promise<number | null> {
    const product = await this.repo.findOneBy({ id: productId });
    return product ? product.stock : null;
  }

  /**
   * Takes units from stock. The check and the update are one statement,
   * so two simultaneous orders cannot both take the last unit.
   */
  async reserve(productId: number, quantity: number): Promise<boolean> {
    const result = await this.repo
      .createQueryBuilder()
      .update(ProductStock)
      .set({ stock: () => 'stock - :quantity' })
      .where('id = :productId AND stock >= :quantity', { productId, quantity })
      .execute();
    return result.affected === 1;
  }
}

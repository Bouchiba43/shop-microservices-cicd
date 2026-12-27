import { Column, Entity, PrimaryColumn } from 'typeorm';

// The part of catalog-service's product table that stock-service needs.
// catalog-service owns the table and its migrations.
@Entity('product')
export class ProductStock {
  @PrimaryColumn()
  id: number;

  @Column()
  stock: number;
}

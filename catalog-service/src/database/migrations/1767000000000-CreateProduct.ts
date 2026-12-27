import { MigrationInterface, QueryRunner } from 'typeorm';

export class CreateProduct1767000000000 implements MigrationInterface {
  name = 'CreateProduct1767000000000';

  // IF NOT EXISTS: adopts databases created before migrations were introduced.
  async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "product" (
        "id" SERIAL PRIMARY KEY,
        "name" character varying NOT NULL,
        "price" numeric(10,2) NOT NULL,
        "stock" integer NOT NULL DEFAULT 0
      )
    `);
  }

  async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query('DROP TABLE "product"');
  }
}

import { MigrationInterface, QueryRunner } from 'typeorm';

export class CreateOrder1767000000000 implements MigrationInterface {
  name = 'CreateOrder1767000000000';

  // IF NOT EXISTS: adopts databases created before migrations were introduced.
  async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "order" (
        "id" SERIAL PRIMARY KEY,
        "productId" integer NOT NULL,
        "quantity" integer NOT NULL,
        "customerEmail" character varying NOT NULL,
        "status" character varying NOT NULL DEFAULT 'confirmed',
        "createdAt" TIMESTAMP NOT NULL DEFAULT now()
      )
    `);
  }

  async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query('DROP TABLE "order"');
  }
}

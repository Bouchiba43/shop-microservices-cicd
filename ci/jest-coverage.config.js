// Coverage of one service, unit and HTTP tests together.
// Used by `npm run test:cov` in each service.
const path = require('node:path');

module.exports = {
  rootDir: process.cwd(),
  roots: ['<rootDir>/src', '<rootDir>/test'],
  testRegex: '\\.(e2e-)?spec\\.ts$',
  moduleFileExtensions: ['js', 'json', 'ts'],
  transform: { '^.+\\.ts$': 'ts-jest' },
  testEnvironment: 'node',
  collectCoverage: true,
  // Without the files that only connect the parts together
  collectCoverageFrom: [
    'src/**/*.ts',
    '!src/**/*.spec.ts',
    '!src/main.ts',
    '!src/**/*.module.ts',
    '!src/database/**',
  ],
  coverageDirectory: 'coverage',
  // text: for the console. cobertura: for Jenkins, with paths from the root of the
  // repository. Several services have a src/metrics.ts, which Jenkins would count
  // as a single file.
  coverageReporters: [
    'text',
    ['cobertura', { projectRoot: path.dirname(process.cwd()) }],
  ],
};

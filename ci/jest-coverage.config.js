// Coverage of one service, unit and HTTP tests together.
// Used by `npm run test:cov` in each service.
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
  // text: for the console. cobertura: for Jenkins.
  coverageReporters: ['text', 'cobertura'],
};

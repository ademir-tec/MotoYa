module.exports = {
  testEnvironment: 'node',
  testMatch: ['<rootDir>/test/sprint2/**/*.test.cjs'],
  collectCoverageFrom: [
    'lib/application/quotes.js', 'lib/application/trips.js',
    'lib/infrastructure/http_routing.js', 'lib/presentation/rest_router.js',
    'lib/domain/trips.js',
  ],
  coverageDirectory: 'coverage/sprint2',
  coverageReporters: ['text', 'json-summary', 'lcov', 'html'],
  coverageThreshold: {
    global: { lines: 60, statements: 60, branches: 40, functions: 55 },
    './src/application/quotes.ts': { lines: 95, branches: 90 },
    './src/presentation/rest_router.ts': { lines: 95, branches: 90 },
    './src/infrastructure/http_routing.ts': { lines: 95, branches: 90 },
  },
  testTimeout: 15000,
};

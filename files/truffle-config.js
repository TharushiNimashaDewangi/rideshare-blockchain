/**
 * truffle-config.js
 * Truffle configuration for local Ganache blockchain
 * K.T.N. Dewangi | 258216F | University of Moratuwa
 */
module.exports = {
  networks: {
    // Local Ganache network
    development: {
      host:    "127.0.0.1",
      port:    8545,          // Ganache default port
      network_id: "*",        // Match any network ID
      gas:     6721975,
      gasPrice: 20000000000,
    },
  },
  compilers: {
    solc: {
      version: "0.8.19",
      settings: {
        optimizer: {
          enabled: true,
          runs: 200
        }
      }
    }
  }
};

/**
 * 2_deploy_contracts.js
 * Deploys both smart contracts to Ganache
 */
const RideRecord   = artifacts.require("RideRecord");
const TrustLedger  = artifacts.require("TrustLedger");

module.exports = function (deployer) {
  deployer.deploy(RideRecord);
  deployer.deploy(TrustLedger);
};

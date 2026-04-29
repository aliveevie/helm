// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {HelmPolicyRegistry} from "../src/HelmPolicyRegistry.sol";
import {HelmExecutor} from "../src/HelmExecutor.sol";
import {MUSDSavingsVaultAdapter, IERC4626Like} from "../src/adapters/MUSDSavingsVaultAdapter.sol";
import {IBorrowerOperations} from "../src/interfaces/IBorrowerOperations.sol";
import {ITroveManager} from "../src/interfaces/ITroveManager.sol";
import {IPriceFeed} from "../src/interfaces/IPriceFeed.sol";

import {MockMUSD} from "../test/mocks/MockMUSD.sol";
import {MockPriceFeed} from "../test/mocks/MockPriceFeed.sol";
import {MockTroveManager} from "../test/mocks/MockTroveManager.sol";
import {MockBorrowerOperations} from "../test/mocks/MockBorrowerOperations.sol";
import {MockSavingsVault} from "../test/mocks/MockSavingsVault.sol";
import {MockPegReporter} from "../test/mocks/MockPegReporter.sol";

/// @notice Local / testnet deployment.
///         Env vars:
///           PRIVATE_KEY             — deployer
///           USE_MOCKS               — "true" to deploy the full mock Mezo stack (default)
///           MUSD_ADDRESS            — required when USE_MOCKS=false
///           BORROWER_OPS_ADDRESS    — required when USE_MOCKS=false
///           TROVE_MANAGER_ADDRESS   — required when USE_MOCKS=false
///           PRICE_FEED_ADDRESS      — required when USE_MOCKS=false
///           SAVINGS_VAULT_ADDRESS   — required when USE_MOCKS=false (ERC-4626-shaped)
///           PEG_REPORTER_ADDRESS    — optional; address(0) ⇒ peg signal disabled
contract Deploy is Script {
    struct Deployment {
        address registry;
        address executor;
        address breaker;
        address adapter;
        address musd;
        address borrowerOps;
        address troveManager;
        address priceFeed;
        address vault;
    }

    function run() external returns (Deployment memory d) {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        bool useMocks = _envOrTrue("USE_MOCKS");

        vm.startBroadcast(pk);

        if (useMocks) {
            MockMUSD musd = new MockMUSD();
            MockPriceFeed priceFeed = new MockPriceFeed(60_000e18);
            MockTroveManager tm = new MockTroveManager();
            MockBorrowerOperations bo = new MockBorrowerOperations(tm, musd);
            MockSavingsVault vault = new MockSavingsVault(IERC20(address(musd)));
            MockPegReporter peg = new MockPegReporter();

            HelmPolicyRegistry registry = new HelmPolicyRegistry();
            HelmExecutor executor = new HelmExecutor(registry, bo, tm, priceFeed, IERC20(address(musd)));
            MUSDSavingsVaultAdapter adapter =
                new MUSDSavingsVaultAdapter(IERC4626Like(address(vault)), address(executor), address(peg));

            d = Deployment({
                registry: address(registry),
                executor: address(executor),
                breaker: address(executor.breaker()),
                adapter: address(adapter),
                musd: address(musd),
                borrowerOps: address(bo),
                troveManager: address(tm),
                priceFeed: address(priceFeed),
                vault: address(vault)
            });
        } else {
            address musd = vm.envAddress("MUSD_ADDRESS");
            address bo = vm.envAddress("BORROWER_OPS_ADDRESS");
            address tm = vm.envAddress("TROVE_MANAGER_ADDRESS");
            address pf = vm.envAddress("PRICE_FEED_ADDRESS");
            address vault = vm.envAddress("SAVINGS_VAULT_ADDRESS");
            address peg = _envOrZero("PEG_REPORTER_ADDRESS");

            HelmPolicyRegistry registry = new HelmPolicyRegistry();
            HelmExecutor executor = new HelmExecutor(
                registry, IBorrowerOperations(bo), ITroveManager(tm), IPriceFeed(pf), IERC20(musd)
            );
            MUSDSavingsVaultAdapter adapter =
                new MUSDSavingsVaultAdapter(IERC4626Like(vault), address(executor), peg);

            d = Deployment({
                registry: address(registry),
                executor: address(executor),
                breaker: address(executor.breaker()),
                adapter: address(adapter),
                musd: musd,
                borrowerOps: bo,
                troveManager: tm,
                priceFeed: pf,
                vault: vault
            });
        }

        vm.stopBroadcast();

        _log(d);
        _writeDeployments(d);
    }

    function _log(Deployment memory d) internal pure {
        console2.log("--- Helm deployment ---");
        console2.log("registry    ", d.registry);
        console2.log("executor    ", d.executor);
        console2.log("breaker     ", d.breaker);
        console2.log("adapter     ", d.adapter);
        console2.log("musd        ", d.musd);
        console2.log("borrowerOps ", d.borrowerOps);
        console2.log("troveManager", d.troveManager);
        console2.log("priceFeed   ", d.priceFeed);
        console2.log("vault       ", d.vault);
    }

    function _writeDeployments(Deployment memory d) internal {
        string memory json = string.concat(
            "{",
            '"registry":"', vm.toString(d.registry), '",',
            '"executor":"', vm.toString(d.executor), '",',
            '"breaker":"', vm.toString(d.breaker), '",',
            '"adapter":"', vm.toString(d.adapter), '",',
            '"musd":"', vm.toString(d.musd), '",',
            '"borrowerOps":"', vm.toString(d.borrowerOps), '",',
            '"troveManager":"', vm.toString(d.troveManager), '",',
            '"priceFeed":"', vm.toString(d.priceFeed), '",',
            '"vault":"', vm.toString(d.vault), '",',
            '"chainId":', vm.toString(block.chainid),
            "}"
        );
        string memory path = string.concat("./deployments/", vm.toString(block.chainid), ".json");
        vm.writeFile(path, json);
    }

    function _envOrTrue(string memory key) internal view returns (bool) {
        try vm.envBool(key) returns (bool v) {
            return v;
        } catch {
            return true;
        }
    }

    function _envOrZero(string memory key) internal view returns (address) {
        try vm.envAddress(key) returns (address v) {
            return v;
        } catch {
            return address(0);
        }
    }
}

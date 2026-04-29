// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {HelmPolicyRegistry} from "../src/HelmPolicyRegistry.sol";
import {HelmExecutor} from "../src/HelmExecutor.sol";
import {HelmCircuitBreaker} from "../src/HelmCircuitBreaker.sol";
import {MUSDSavingsVaultAdapter, IERC4626Like} from "../src/adapters/MUSDSavingsVaultAdapter.sol";
import {PolicyLib, RiskPolicy} from "../src/libs/PolicyLib.sol";

import {MockMUSD} from "./mocks/MockMUSD.sol";
import {MockPriceFeed} from "./mocks/MockPriceFeed.sol";
import {MockTroveManager} from "./mocks/MockTroveManager.sol";
import {MockBorrowerOperations} from "./mocks/MockBorrowerOperations.sol";
import {MockSavingsVault} from "./mocks/MockSavingsVault.sol";
import {MockPegReporter} from "./mocks/MockPegReporter.sol";

abstract contract HelmBaseTest is Test {
    HelmPolicyRegistry internal registry;
    HelmExecutor internal executor;
    HelmCircuitBreaker internal breaker;
    MUSDSavingsVaultAdapter internal adapter;
    MockMUSD internal musd;
    MockPriceFeed internal priceFeed;
    MockTroveManager internal troveManager;
    MockBorrowerOperations internal borrowerOps;
    MockSavingsVault internal vault;
    MockPegReporter internal peg;

    uint256 internal constant BTC_PRICE = 60_000e18;
    uint256 internal constant WAD = 1e18;

    uint256 internal alicePk = 0xA11CE;
    address internal alice;
    uint256 internal bobPk = 0xB0B;
    address internal bob;

    function _deployStack() internal {
        musd = new MockMUSD();
        priceFeed = new MockPriceFeed(BTC_PRICE);
        troveManager = new MockTroveManager();
        borrowerOps = new MockBorrowerOperations(troveManager, musd);
        vault = new MockSavingsVault(IERC20(address(musd)));
        peg = new MockPegReporter();

        registry = new HelmPolicyRegistry();
        executor = new HelmExecutor(registry, borrowerOps, troveManager, priceFeed, IERC20(address(musd)));
        breaker = executor.breaker();
        adapter = new MUSDSavingsVaultAdapter(IERC4626Like(address(vault)), address(executor), address(peg));

        alice = vm.addr(alicePk);
        bob = vm.addr(bobPk);
        vm.label(alice, "alice");
        vm.label(bob, "bob");
        vm.label(address(registry), "registry");
        vm.label(address(executor), "executor");
        vm.label(address(breaker), "breaker");
        vm.label(address(adapter), "adapter");
        vm.label(address(vault), "vault");
    }

    function _defaultPolicy(address owner) internal view returns (RiskPolicy memory p) {
        address[] memory venues = new address[](1);
        venues[0] = address(adapter);
        p = RiskPolicy({
            owner: owner,
            targetICR: 2.5e18,
            minICR: 1.5e18,
            maxDeployedBps: 8000,
            allowedVenues: venues,
            maxPerVenueBps: 10000,
            volatilityCircuitBps: 1500,
            venueHealthFloor: 0.7e18,
            nonce: registry.nonces(owner),
            deadline: block.timestamp + 1 days
        });
    }

    function _signPolicy(uint256 pk, RiskPolicy memory p) internal view returns (bytes memory) {
        bytes32 digest = registry.hashPolicy(p);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(pk, digest);
        return abi.encodePacked(r, s, v);
    }

    function _setPolicy(uint256 pk, RiskPolicy memory p) internal {
        bytes memory sig = _signPolicy(pk, p);
        registry.setPolicy(p, sig);
    }

    function _setupUser(address user, uint256 pk, uint256 coll, uint256 debt) internal returns (RiskPolicy memory p) {
        p = _defaultPolicy(user);
        _setPolicy(pk, p);
        troveManager.setTrove(user, coll, debt);
        musd.mint(user, debt);
        vm.prank(user);
        executor.initialize();
        vm.prank(user);
        musd.approve(address(executor), type(uint256).max);
    }
}

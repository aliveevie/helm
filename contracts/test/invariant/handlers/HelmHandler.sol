// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {StdUtils} from "forge-std/StdUtils.sol";

import {HelmExecutor} from "../../../src/HelmExecutor.sol";
import {HelmPolicyRegistry} from "../../../src/HelmPolicyRegistry.sol";
import {HelmCircuitBreaker} from "../../../src/HelmCircuitBreaker.sol";
import {PolicyLib, RiskPolicy} from "../../../src/libs/PolicyLib.sol";
import {MockMUSD} from "../../mocks/MockMUSD.sol";
import {MockPriceFeed} from "../../mocks/MockPriceFeed.sol";
import {MockTroveManager} from "../../mocks/MockTroveManager.sol";
import {MockSavingsVault} from "../../mocks/MockSavingsVault.sol";
import {IHelmVenueAdapter} from "../../../src/interfaces/IHelmVenueAdapter.sol";

contract HelmHandler is Test {
    HelmExecutor public immutable executor;
    HelmPolicyRegistry public immutable registry;
    HelmCircuitBreaker public immutable breaker;
    MockMUSD public immutable musd;
    MockPriceFeed public immutable priceFeed;
    MockTroveManager public immutable troveManager;
    MockSavingsVault public immutable vault;

    address public immutable user;
    address public immutable adapter;

    uint256 public ticks;
    uint256 public deposits;
    uint256 public withdrawals;
    uint256 public priceMoves;
    uint256 public breakerTrips;
    uint256 public lastTickedPrice;
    bool public tickPending; // true when state has changed (reset/price move) but no tick has run since.

    constructor(
        HelmExecutor _executor,
        HelmPolicyRegistry _registry,
        MockMUSD _musd,
        MockPriceFeed _priceFeed,
        MockTroveManager _troveManager,
        MockSavingsVault _vault,
        address _user,
        address _adapter
    ) {
        executor = _executor;
        registry = _registry;
        breaker = _executor.breaker();
        musd = _musd;
        priceFeed = _priceFeed;
        troveManager = _troveManager;
        vault = _vault;
        user = _user;
        adapter = _adapter;
    }

    function handle_tick(uint256 vol) external {
        vol = bound(vol, 0, 5000);
        vm.warp(block.timestamp + executor.MIN_TICK_INTERVAL() + 1);
        try executor.tick(user, vol) {
            ticks++;
            lastTickedPrice = priceFeed.lastGoodPrice();
            tickPending = false;
            if (breaker.isTripped(user)) breakerTrips++;
        } catch {}
    }

    function handle_setPrice(uint256 seed) external {
        uint256 newPrice = bound(seed, 20_000e18, 120_000e18);
        priceFeed.setPrice(newPrice);
        priceMoves++;
        tickPending = true;
    }

    function handle_depositIdle(uint256 amount) external {
        amount = bound(amount, 0, 5_000e18);
        if (amount == 0) return;
        musd.mint(user, amount);
        vm.prank(user);
        musd.approve(address(executor), amount);
        vm.prank(user);
        try executor.depositIdle(amount) {
            deposits++;
        } catch {}
    }

    function handle_withdrawIdle(uint256 amount) external {
        (bool active,,, uint256 idle) = executor.accounts(user);
        if (!active || idle == 0) return;
        amount = bound(amount, 1, idle);
        vm.prank(user);
        try executor.withdrawIdle(amount) {
            withdrawals++;
        } catch {}
    }

    function handle_resetBreaker() external {
        if (!breaker.isTripped(user)) return;
        vm.prank(user);
        breaker.reset();
        tickPending = true;
    }

    function handle_attackerCall(address attacker, uint256 amount) external {
        if (attacker == user || attacker == address(executor) || attacker == address(0)) return;
        // Attacker cannot withdrawIdle — they are not active.
        vm.prank(attacker);
        try executor.withdrawIdle(amount) {} catch {}
        // Attacker cannot revoke alice's helm.
        vm.prank(attacker);
        try executor.revokeHelm() {} catch {}
        // Attacker cannot reset alice's breaker.
        vm.prank(attacker);
        try breaker.reset() {} catch {}
    }
}

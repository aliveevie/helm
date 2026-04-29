// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {HelmBaseTest} from "./HelmBase.t.sol";
import {HelmExecutor} from "../src/HelmExecutor.sol";
import {HelmCircuitBreaker} from "../src/HelmCircuitBreaker.sol";
import {PolicyLib, RiskPolicy} from "../src/libs/PolicyLib.sol";

contract HelmExecutorTest is HelmBaseTest {
    uint256 internal constant COLL = 1e18; // 1 BTC
    uint256 internal constant DEBT = 20_000e18;

    function setUp() public {
        _deployStack();
    }

    function _seedAlice() internal returns (RiskPolicy memory p) {
        p = _setupUser(alice, alicePk, COLL, DEBT);
        vm.prank(alice);
        executor.depositIdle(DEBT);
    }

    function _advance() internal {
        vm.warp(block.timestamp + executor.MIN_TICK_INTERVAL() + 1);
    }

    function test_initialize_requiresPolicy() public {
        vm.prank(alice);
        vm.expectRevert(HelmExecutor.NoPolicy.selector);
        executor.initialize();
    }

    function test_happyPath_rebalanceUp_thenHealthy() public {
        _seedAlice();
        _advance();

        HelmExecutor.TickReport memory r = executor.tick(alice, 100);
        assertEq(uint8(r.state), uint8(HelmExecutor.State.REBALANCE));
        assertGt(executor.deployedMUSDOf(alice), 0);

        _advance();
        r = executor.tick(alice, 100);
        assertEq(uint8(r.state), uint8(HelmExecutor.State.HEALTHY));
    }

    function test_defend_whenIcrDrops() public {
        _seedAlice();
        _advance();
        executor.tick(alice, 100);

        // BTC price drops ~40%: ICR was coll*price/debt = 60k/20k = 3.0 → 36k/20k = 1.8
        priceFeed.setPrice(36_000e18);
        _advance();

        uint256 debtBefore = troveManager.getTroveDebt(alice);
        HelmExecutor.TickReport memory r = executor.tick(alice, 100);
        assertEq(uint8(r.state), uint8(HelmExecutor.State.DEFEND));
        assertLt(troveManager.getTroveDebt(alice), debtBefore);
    }

    function test_circuitBreak_tripsOnVolatility_fullUnwind() public {
        RiskPolicy memory p = _seedAlice();
        _advance();
        executor.tick(alice, 100); // deploy
        assertGt(executor.deployedMUSDOf(alice), 0);

        _advance();
        HelmExecutor.TickReport memory r = executor.tick(alice, p.volatilityCircuitBps + 1);
        assertEq(uint8(r.state), uint8(HelmExecutor.State.CIRCUIT_BREAK));
        assertTrue(breaker.isTripped(alice));
        assertEq(executor.deployedMUSDOf(alice), 0, "fully unwound");
    }

    function test_circuitBreak_noNewDepositsWhileTripped() public {
        RiskPolicy memory p = _seedAlice();
        _advance();
        executor.tick(alice, p.volatilityCircuitBps + 1);
        assertTrue(breaker.isTripped(alice));

        _advance();
        HelmExecutor.TickReport memory r = executor.tick(alice, 10);
        assertEq(uint8(r.state), uint8(HelmExecutor.State.CIRCUIT_BREAK));
        assertEq(executor.deployedMUSDOf(alice), 0);
    }

    function test_resetBreaker_ownerOnly() public {
        RiskPolicy memory p = _seedAlice();
        _advance();
        executor.tick(alice, p.volatilityCircuitBps + 1);

        vm.prank(bob);
        vm.expectRevert(HelmCircuitBreaker.NotTripped.selector);
        breaker.reset();

        vm.prank(alice);
        breaker.reset();
        assertFalse(breaker.isTripped(alice));
    }

    function test_keeperCannotDrainToForeignAddress() public {
        _seedAlice();
        _advance();
        executor.tick(alice, 100); // deploy
        uint256 deployedBefore = executor.deployedMUSDOf(alice);
        assertGt(deployedBefore, 0);

        // Attacker cannot rewrite alice's policy — only her signature counts.
        RiskPolicy memory bad = _defaultPolicy(alice);
        bad.allowedVenues = new address[](1);
        bad.allowedVenues[0] = address(0xBAD);
        bad.nonce = registry.nonces(alice);
        bytes memory badSig = _signPolicy(bobPk, bad);
        vm.expectRevert();
        registry.setPolicy(bad, badSig);

        // Even if alice herself swaps to a foreign "venue", the foreign address reports
        // health 0 (no code → staticcall fails) so the breaker trips immediately and the
        // executor unwinds back to idle MUSD held by the executor on alice's behalf.
        bytes memory sig = _signPolicy(alicePk, bad);
        registry.setPolicy(bad, sig);
        _advance();
        HelmExecutor.TickReport memory r = executor.tick(alice, 10);
        assertEq(uint8(r.state), uint8(HelmExecutor.State.CIRCUIT_BREAK));
        assertEq(executor.deployedMUSDOf(alice), 0, "all funds unwound to idle");
        assertEq(musd.balanceOf(address(0xBAD)), 0, "no funds at foreign address");
    }

    function test_emergencyUnwind_returnsAllFunds() public {
        _seedAlice();
        _advance();
        executor.tick(alice, 100);

        uint256 balBefore = musd.balanceOf(alice);
        vm.prank(alice);
        executor.emergencyUnwind();
        assertEq(executor.deployedMUSDOf(alice), 0);
        assertGt(musd.balanceOf(alice), balBefore);
    }

    function test_revokeHelm_deactivatesAccount() public {
        _seedAlice();
        _advance();
        executor.tick(alice, 100);

        vm.prank(alice);
        executor.revokeHelm();

        _advance();
        vm.expectRevert(HelmExecutor.NotActive.selector);
        executor.tick(alice, 100);
    }

    function test_minTickInterval_enforced() public {
        _seedAlice();
        _advance();
        executor.tick(alice, 100);

        vm.expectRevert(HelmExecutor.TickTooSoon.selector);
        executor.tick(alice, 100);
    }

    function test_withdrawIdle_ownerOnly() public {
        _seedAlice();

        vm.prank(bob);
        vm.expectRevert(HelmExecutor.NotActive.selector);
        executor.withdrawIdle(1);
    }
}

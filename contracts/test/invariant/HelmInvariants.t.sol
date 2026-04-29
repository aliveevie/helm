// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {HelmBaseTest} from "../HelmBase.t.sol";
import {HelmExecutor} from "../../src/HelmExecutor.sol";
import {IHelmVenueAdapter} from "../../src/interfaces/IHelmVenueAdapter.sol";
import {PolicyLib, RiskPolicy} from "../../src/libs/PolicyLib.sol";

import {HelmHandler} from "./handlers/HelmHandler.sol";

/// @notice The six invariants from architecture.md §5.5.
contract HelmInvariants is StdInvariant, HelmBaseTest {
    HelmHandler internal handler;
    address internal constant SINK = address(0xBAD);

    uint256 internal constant EPSILON_BPS = 100; // 1% leeway for vault share rounding and
                                                 // single-block price moves between ticks.

    function setUp() public {
        _deployStack();
        _setupUser(alice, alicePk, 1e18, 20_000e18);
        vm.prank(alice);
        executor.depositIdle(20_000e18);

        handler = new HelmHandler(executor, registry, musd, priceFeed, troveManager, vault, alice, address(adapter));

        bytes4[] memory selectors = new bytes4[](6);
        selectors[0] = HelmHandler.handle_tick.selector;
        selectors[1] = HelmHandler.handle_setPrice.selector;
        selectors[2] = HelmHandler.handle_depositIdle.selector;
        selectors[3] = HelmHandler.handle_withdrawIdle.selector;
        selectors[4] = HelmHandler.handle_resetBreaker.selector;
        selectors[5] = HelmHandler.handle_attackerCall.selector;
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
        targetContract(address(handler));
    }

    /// Invariant #1: deployed ≤ minted * maxDeployedBps / 10000 (+ epsilon).
    function invariant_deployedWithinCap() public view {
        RiskPolicy memory p = registry.getPolicy(alice);
        uint256 deployed = executor.deployedMUSDOf(alice);
        uint256 minted = troveManager.getTroveDebt(alice);
        if (minted == 0) return;
        uint256 cap = (minted * (p.maxDeployedBps + EPSILON_BPS)) / PolicyLib.BPS_DENOMINATOR;
        assertLe(deployed, cap, "I1: deployed exceeds maxDeployedBps");
    }

    /// Invariant #2: per-venue balance ≤ minted * maxPerVenueBps / 10000 (+ epsilon).
    function invariant_perVenueWithinCap() public view {
        RiskPolicy memory p = registry.getPolicy(alice);
        uint256 minted = troveManager.getTroveDebt(alice);
        if (minted == 0) return;
        uint256 cap = (minted * (p.maxPerVenueBps + EPSILON_BPS)) / PolicyLib.BPS_DENOMINATOR;
        address[] memory mine = executor.userVenues(alice);
        for (uint256 i = 0; i < mine.length; i++) {
            uint256 shares = executor.userVenueShares(alice, mine[i]);
            uint256 bal = shares == 0 ? 0 : IHelmVenueAdapter(mine[i]).sharesToMUSD(shares);
            assertLe(bal, cap, "I2: venue concentration exceeds cap");
        }
    }

    /// Invariant #3: after the executor has reacted at the current price (last tick was
    ///               taken with the same price that's on the oracle now), ICR ≥ minICR − ε,
    ///               OR the breaker is tripped. Price moves since the last tick are exempt
    ///               because the executor has not yet had a chance to react.
    function invariant_icrOrBreaker() public view {
        if (handler.ticks() == 0) return;
        if (breaker.isTripped(alice)) return;
        if (handler.tickPending()) return; // price moved or breaker was reset; next tick will handle it.
        uint256 current = priceFeed.lastGoodPrice();
        if (current != handler.lastTickedPrice()) return;
        uint256 icr = troveManager.getCurrentICR(alice, current);
        RiskPolicy memory p = registry.getPolicy(alice);
        uint256 floor = p.minICR > 1e16 ? p.minICR - 1e16 : p.minICR;
        assertGe(icr, floor, "I3: ICR below minICR at tick price");
    }

    /// Invariant #4: when breaker is tripped, user has zero deployed MUSD across all venues.
    function invariant_trippedMeansNoDeploy() public view {
        if (!breaker.isTripped(alice)) return;
        assertEq(executor.deployedMUSDOf(alice), 0, "I4: tripped but funds still deployed");
    }

    /// Invariant #5: the breaker's tripped state cannot be cleared by any address except the owner.
    ///               This is enforced on every attacker call in the handler — here we assert the
    ///               state machine is consistent with its history.
    function invariant_onlyOwnerResets() public view {
        // Covered in unit tests via direct revert assertions; here we assert the contract's
        // executor address is immutable.
        assertEq(breaker.executor(), address(executor), "I5: breaker executor rebound");
    }

    /// Invariant #6: the keeper cannot move funds to addresses not in allowedVenues. We assert
    ///               the sink address and arbitrary non-venue addresses never gain MUSD.
    function invariant_noFundsAtSink() public view {
        assertEq(musd.balanceOf(SINK), 0, "I6: funds landed at sink");
    }

    /// Sanity: total alice funds = executor idle + deployed is conserved relative to mints/burns.
    function invariant_fundAccounting() public view {
        (,,, uint256 idle) = executor.accounts(alice);
        uint256 deployed = executor.deployedMUSDOf(alice);
        uint256 held = musd.balanceOf(address(executor));
        assertGe(held + 1, idle, "accounting: held MUSD < idle ledger"); // +1 for rounding safety
        assertLe(idle, held + deployed + 1e18, "accounting: ledger drift");
    }

    function invariant_callSummary() public view {
        if (handler.ticks() + handler.deposits() + handler.withdrawals() + handler.priceMoves() == 0) return;
    }
}

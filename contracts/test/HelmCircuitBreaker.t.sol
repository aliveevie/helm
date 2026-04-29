// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {HelmCircuitBreaker} from "../src/HelmCircuitBreaker.sol";

contract HelmCircuitBreakerTest is Test {
    HelmCircuitBreaker internal breaker;
    address internal executor = address(0xEE);
    address internal user = address(0xA11CE);

    function setUp() public {
        vm.prank(executor);
        breaker = new HelmCircuitBreaker(executor);
    }

    function _sig(uint256 vol, uint256 volThresh, uint256 h, uint256 hFloor, uint256 icr, uint256 minICR)
        internal
        pure
        returns (HelmCircuitBreaker.Signals memory)
    {
        return HelmCircuitBreaker.Signals({
            volatilityBps: vol,
            volatilityThresholdBps: volThresh,
            venueHealth: h,
            venueHealthFloor: hFloor,
            icr: icr,
            minICR: minICR
        });
    }

    function test_tripsOnICR() public {
        vm.prank(executor);
        bool tripped = breaker.checkAndUpdate(user, _sig(100, 1000, 1e18, 5e17, 1.2e18, 1.5e18));
        assertTrue(tripped);
        HelmCircuitBreaker.BreakerState memory s = breaker.stateOf(user);
        assertEq(uint8(s.reason), uint8(HelmCircuitBreaker.Reason.ICR));
        assertEq(s.signal, 1.2e18);
    }

    function test_tripsOnVolatility() public {
        vm.prank(executor);
        bool tripped = breaker.checkAndUpdate(user, _sig(2000, 1500, 1e18, 5e17, 3e18, 1.5e18));
        assertTrue(tripped);
        assertEq(uint8(breaker.stateOf(user).reason), uint8(HelmCircuitBreaker.Reason.VOLATILITY));
    }

    function test_tripsOnVenueHealth() public {
        vm.prank(executor);
        bool tripped = breaker.checkAndUpdate(user, _sig(100, 1500, 4e17, 5e17, 3e18, 1.5e18));
        assertTrue(tripped);
        assertEq(uint8(breaker.stateOf(user).reason), uint8(HelmCircuitBreaker.Reason.VENUE_HEALTH));
    }

    function test_icrTakesPrecedenceOverVol() public {
        vm.prank(executor);
        breaker.checkAndUpdate(user, _sig(9999, 1500, 4e17, 5e17, 1.2e18, 1.5e18));
        assertEq(uint8(breaker.stateOf(user).reason), uint8(HelmCircuitBreaker.Reason.ICR));
    }

    function test_healthyDoesNotTrip() public {
        vm.prank(executor);
        bool tripped = breaker.checkAndUpdate(user, _sig(100, 1500, 9e17, 5e17, 3e18, 1.5e18));
        assertFalse(tripped);
        assertFalse(breaker.isTripped(user));
    }

    function test_doesNotAutoReset() public {
        vm.prank(executor);
        breaker.checkAndUpdate(user, _sig(100, 1500, 4e17, 5e17, 3e18, 1.5e18));
        assertTrue(breaker.isTripped(user));

        // Healthy signals after tripping — still tripped.
        vm.prank(executor);
        breaker.checkAndUpdate(user, _sig(0, 1500, 1e18, 5e17, 3e18, 1.5e18));
        assertTrue(breaker.isTripped(user));
    }

    function test_onlyOwnerCanReset() public {
        vm.prank(executor);
        breaker.checkAndUpdate(user, _sig(0, 1500, 4e17, 5e17, 3e18, 1.5e18));

        vm.expectRevert(HelmCircuitBreaker.NotTripped.selector);
        breaker.reset();

        vm.prank(user);
        breaker.reset();
        assertFalse(breaker.isTripped(user));
    }

    function test_onlyExecutorCanUpdate() public {
        vm.expectRevert(HelmCircuitBreaker.NotExecutor.selector);
        breaker.checkAndUpdate(user, _sig(0, 1500, 4e17, 5e17, 3e18, 1.5e18));
    }
}

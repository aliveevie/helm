// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {HelmBaseTest} from "./HelmBase.t.sol";
import {HelmPolicyRegistry} from "../src/HelmPolicyRegistry.sol";
import {PolicyLib, RiskPolicy} from "../src/libs/PolicyLib.sol";

contract HelmPolicyRegistryTest is HelmBaseTest {
    function setUp() public {
        _deployStack();
    }

    function test_setPolicy_validSignature_writes() public {
        RiskPolicy memory p = _defaultPolicy(alice);
        bytes memory sig = _signPolicy(alicePk, p);

        registry.setPolicy(p, sig);

        assertTrue(registry.hasPolicy(alice), "has policy");
        assertEq(registry.nonces(alice), 1, "nonce bumped");
        RiskPolicy memory stored = registry.getPolicy(alice);
        assertEq(stored.owner, alice);
        assertEq(stored.targetICR, p.targetICR);
    }

    function test_setPolicy_relayable_byAnyone() public {
        RiskPolicy memory p = _defaultPolicy(alice);
        bytes memory sig = _signPolicy(alicePk, p);

        vm.prank(bob);
        registry.setPolicy(p, sig);

        assertTrue(registry.hasPolicy(alice));
    }

    function test_setPolicy_rejectsWrongSigner() public {
        RiskPolicy memory p = _defaultPolicy(alice);
        bytes memory sig = _signPolicy(bobPk, p);
        vm.expectRevert(HelmPolicyRegistry.InvalidSignature.selector);
        registry.setPolicy(p, sig);
    }

    function test_setPolicy_rejectsExpired() public {
        RiskPolicy memory p = _defaultPolicy(alice);
        p.deadline = block.timestamp - 1;
        bytes memory sig = _signPolicy(alicePk, p);
        vm.expectRevert(HelmPolicyRegistry.DeadlineExpired.selector);
        registry.setPolicy(p, sig);
    }

    function test_setPolicy_rejectsReplay() public {
        RiskPolicy memory p = _defaultPolicy(alice);
        bytes memory sig = _signPolicy(alicePk, p);
        registry.setPolicy(p, sig);

        vm.expectRevert(abi.encodeWithSelector(HelmPolicyRegistry.WrongNonce.selector, uint256(1), uint256(0)));
        registry.setPolicy(p, sig);
    }

    function test_setPolicy_rejectsInvalidFields() public {
        RiskPolicy memory p = _defaultPolicy(alice);
        p.minICR = 1e18; // below MCR
        bytes memory sig = _signPolicy(alicePk, p);
        vm.expectRevert(bytes("PolicyLib: minICR < MCR"));
        registry.setPolicy(p, sig);
    }

    function test_revokePolicy_clears() public {
        RiskPolicy memory p = _defaultPolicy(alice);
        _setPolicy(alicePk, p);
        vm.prank(alice);
        registry.revokePolicy();
        assertFalse(registry.hasPolicy(alice));
        assertEq(registry.nonces(alice), 2, "nonce bumped on revoke");
    }

    function test_domainSeparator_changesAcrossChains() public {
        bytes32 before = registry.domainSeparator();
        vm.chainId(block.chainid + 1);
        bytes32 nowDs = registry.domainSeparator();
        assertTrue(before != nowDs, "domain separator rotates with chainId");
    }

    function test_hashPolicy_deterministic() public {
        RiskPolicy memory p = _defaultPolicy(alice);
        bytes32 a = registry.hashPolicy(p);
        bytes32 b = registry.hashPolicy(p);
        assertEq(a, b);
    }
}

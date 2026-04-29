// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {PolicyLib, RiskPolicy} from "./libs/PolicyLib.sol";

/// @title HelmPolicyRegistry
/// @notice Stores EIP-712-signed risk policies per user. Every keeper action is bounded by
///         the policy that the user has signed and that lives in this contract's storage.
contract HelmPolicyRegistry {
    using PolicyLib for RiskPolicy;

    string public constant NAME = "Helm";
    string public constant VERSION = "1";

    bytes32 private constant _EIP712_DOMAIN_TYPEHASH = keccak256(
        "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"
    );

    bytes32 public immutable DOMAIN_SEPARATOR;
    uint256 public immutable CACHED_CHAIN_ID;

    mapping(address => RiskPolicy) private _policies;
    mapping(address => bytes32) private _policyHashes;
    mapping(address => uint256) public nonces;

    event PolicySet(address indexed owner, bytes32 policyHash, uint256 nonce);
    event PolicyRevoked(address indexed owner);

    error InvalidSignature();
    error DeadlineExpired();
    error WrongNonce(uint256 expected, uint256 provided);
    error NotOwner();

    constructor() {
        CACHED_CHAIN_ID = block.chainid;
        DOMAIN_SEPARATOR = _buildDomainSeparator(block.chainid);
    }

    function domainSeparator() public view returns (bytes32) {
        if (block.chainid == CACHED_CHAIN_ID) return DOMAIN_SEPARATOR;
        return _buildDomainSeparator(block.chainid);
    }

    function _buildDomainSeparator(uint256 chainId_) private view returns (bytes32) {
        return keccak256(
            abi.encode(
                _EIP712_DOMAIN_TYPEHASH,
                keccak256(bytes(NAME)),
                keccak256(bytes(VERSION)),
                chainId_,
                address(this)
            )
        );
    }

    function hashPolicy(RiskPolicy memory policy) public view returns (bytes32) {
        return keccak256(abi.encodePacked("\x19\x01", domainSeparator(), policy.hash()));
    }

    /// @notice Sets a new policy for msg.sender by submitting `policy` and the EIP-712 signature
    ///         produced by `policy.owner`. Replay-protected by `nonce` and `deadline`.
    /// @dev    Any address may relay the transaction (gasless flows), but the signer must match
    ///         `policy.owner`.
    function setPolicy(RiskPolicy calldata policy, bytes calldata signature) external {
        if (policy.deadline < block.timestamp) revert DeadlineExpired();
        uint256 expectedNonce = nonces[policy.owner];
        if (policy.nonce != expectedNonce) revert WrongNonce(expectedNonce, policy.nonce);

        policy.validate();

        bytes32 digest = hashPolicy(policy);
        address signer = ECDSA.recover(digest, signature);
        if (signer != policy.owner) revert InvalidSignature();

        _policies[policy.owner] = policy;
        bytes32 pHash = policy.hash();
        _policyHashes[policy.owner] = pHash;
        nonces[policy.owner] = expectedNonce + 1;

        emit PolicySet(policy.owner, pHash, expectedNonce);
    }

    /// @notice Owner-only revocation. Clears the policy so the executor cannot act.
    function revokePolicy() external {
        if (_policyHashes[msg.sender] == bytes32(0)) revert NotOwner();
        delete _policies[msg.sender];
        delete _policyHashes[msg.sender];
        nonces[msg.sender]++;
        emit PolicyRevoked(msg.sender);
    }

    function getPolicy(address owner) external view returns (RiskPolicy memory) {
        return _policies[owner];
    }

    function policyHashOf(address owner) external view returns (bytes32) {
        return _policyHashes[owner];
    }

    function hasPolicy(address owner) external view returns (bool) {
        return _policyHashes[owner] != bytes32(0);
    }
}

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";

contract GovernedBox is Ownable {
    string public policyText;
    uint256 public policyVersion;
    address public governance;

    event GovernanceSet(address indexed governance);
    event PolicyUpdated(string policyText, uint256 policyVersion);

    constructor(address initialOwner, string memory initialPolicyText) Ownable(initialOwner) {
        policyText = initialPolicyText;
        policyVersion = 1;
    }

    modifier onlyGovernance() {
        require(msg.sender == governance, "not governance");
        _;
    }

    function setGovernance(address governanceAddress) external onlyOwner {
        require(governanceAddress != address(0), "invalid governance");
        governance = governanceAddress;
        emit GovernanceSet(governanceAddress);
    }

    function updatePolicy(string calldata newPolicyText) external onlyGovernance {
        policyText = newPolicyText;
        policyVersion += 1;

        emit PolicyUpdated(newPolicyText, policyVersion);
    }
}

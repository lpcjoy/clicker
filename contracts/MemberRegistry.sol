// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";

contract MemberRegistry is Ownable {
    mapping(address => bool) private _members;
    address[] private _memberList;

    event MemberAdded(address indexed member);

    constructor(address initialOwner) Ownable(initialOwner) {}

    function addMember(address member) public onlyOwner {
        require(member != address(0), "invalid member");
        require(!_members[member], "member exists");

        _members[member] = true;
        _memberList.push(member);

        emit MemberAdded(member);
    }

    function addMembers(address[] calldata members) external onlyOwner {
        for (uint256 index = 0; index < members.length; index++) {
            addMember(members[index]);
        }
    }

    function isMember(address account) external view returns (bool) {
        return _members[account];
    }

    function getMembers() external view returns (address[] memory) {
        return _memberList;
    }

    function memberCount() external view returns (uint256) {
        return _memberList.length;
    }
}


// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "./GovernedBox.sol";
import "./MemberRegistry.sol";

contract ContextGovernance is Ownable {
    enum ContextType {
        RepresentativeElection,
        ProposalVote
    }

    enum ContextStatus {
        Grouping,
        Election,
        Proposal,
        Completed
    }

    struct ContextData {
        uint256 id;
        string name;
        string description;
        ContextType contextType;
        uint256 parentContextId;
        uint256 finalRepresentativeTarget;
        ContextStatus status;
        address creator;
        uint256 participantCount;
        uint256 groupCount;
        uint256 electedGroupCount;
    }

    struct Group {
        uint256 id;
        uint256 contextId;
        string name;
        address creator;
        bool locked;
        uint256 memberCount;
        address representative;
        bool representativeFinalized;
    }

    struct Proposal {
        uint256 id;
        uint256 contextId;
        string title;
        string description;
        address proposer;
        string proposedPolicyText;
        uint256 yesVotes;
        uint256 noVotes;
        bool executed;
    }

    MemberRegistry public immutable memberRegistry;
    GovernedBox public immutable governedBox;

    uint256 public contextCount;

    mapping(uint256 => ContextData) private _contexts;
    mapping(uint256 => mapping(address => bool)) private _contextParticipants;
    mapping(uint256 => address[]) private _contextParticipantList;

    mapping(uint256 => mapping(address => uint256)) private _memberGroup;
    mapping(uint256 => mapping(uint256 => Group)) private _groups;
    mapping(uint256 => mapping(uint256 => address[])) private _groupMembers;
    mapping(uint256 => mapping(uint256 => mapping(address => bool))) private _groupVoted;
    mapping(uint256 => mapping(uint256 => mapping(address => uint256))) private _groupVoteTally;
    mapping(uint256 => mapping(uint256 => uint256)) private _groupVoteCount;

    mapping(uint256 => address[]) private _representatives;
    mapping(uint256 => mapping(address => bool)) private _isRepresentative;

    mapping(uint256 => mapping(uint256 => Proposal)) private _proposals;
    mapping(uint256 => uint256) private _proposalCount;
    mapping(uint256 => mapping(uint256 => mapping(address => bool))) private _proposalVoted;

    event ContextCreated(
        uint256 indexed contextId,
        string name,
        ContextType indexed contextType,
        uint256 indexed parentContextId
    );
    event GroupCreated(uint256 indexed contextId, uint256 indexed groupId, string name, address creator);
    event GroupJoined(uint256 indexed contextId, uint256 indexed groupId, address indexed member);
    event ContextGroupsLocked(uint256 indexed contextId);
    event RepresentativeVoteCast(
        uint256 indexed contextId,
        uint256 indexed groupId,
        address indexed voter,
        address candidate
    );
    event RepresentativeFinalized(
        uint256 indexed contextId,
        uint256 indexed groupId,
        address indexed representative
    );
    event ChildContextCreated(uint256 indexed parentContextId, uint256 indexed childContextId, ContextType contextType);
    event ProposalCreated(uint256 indexed contextId, uint256 indexed proposalId, address indexed proposer);
    event ProposalVoteCast(uint256 indexed contextId, uint256 indexed proposalId, address indexed voter, bool support);
    event ProposalExecuted(uint256 indexed contextId, uint256 indexed proposalId, string newPolicyText);
    event ContextCompleted(uint256 indexed contextId);

    constructor(address registryAddress, address governedBoxAddress, address initialOwner) Ownable(initialOwner) {
        require(registryAddress != address(0), "invalid registry");
        require(governedBoxAddress != address(0), "invalid box");

        memberRegistry = MemberRegistry(registryAddress);
        governedBox = GovernedBox(governedBoxAddress);
    }

    modifier contextExists(uint256 contextId) {
        require(_contexts[contextId].id != 0, "context not found");
        _;
    }

    modifier onlyContextParticipant(uint256 contextId) {
        require(_contextParticipants[contextId][msg.sender], "not context participant");
        _;
    }

    function createRootContext(
        string calldata name,
        string calldata description,
        ContextType contextType,
        uint256 finalRepresentativeTarget,
        address[] calldata participants
    ) external onlyOwner returns (uint256) {
        return _createContext(name, description, contextType, 0, finalRepresentativeTarget, participants);
    }

    function createChildContextFromRepresentatives(
        uint256 parentContextId,
        string calldata name,
        string calldata description,
        ContextType contextType
    ) external onlyOwner contextExists(parentContextId) returns (uint256) {
        ContextData storage parentContext = _contexts[parentContextId];
        require(parentContext.contextType == ContextType.RepresentativeElection, "parent not election");
        require(parentContext.status == ContextStatus.Completed, "parent not completed");
        require(_representatives[parentContextId].length > 0, "no representatives");
        if (contextType == ContextType.RepresentativeElection) {
            require(
                _representatives[parentContextId].length > parentContext.finalRepresentativeTarget,
                "terminal target reached"
            );
        }

        uint256 childContextId = _createContext(
            name,
            description,
            contextType,
            parentContextId,
            parentContext.finalRepresentativeTarget,
            _representatives[parentContextId]
        );

        emit ChildContextCreated(parentContextId, childContextId, contextType);

        return childContextId;
    }

    function createGroup(
        uint256 contextId,
        string calldata name
    ) external contextExists(contextId) onlyContextParticipant(contextId) returns (uint256) {
        ContextData storage contextItem = _contexts[contextId];
        require(contextItem.contextType == ContextType.RepresentativeElection, "not election context");
        require(contextItem.status == ContextStatus.Grouping, "grouping closed");
        require(bytes(name).length > 0, "name required");
        require(_memberGroup[contextId][msg.sender] == 0, "already in group");

        contextItem.groupCount += 1;
        uint256 groupId = contextItem.groupCount;

        Group storage group = _groups[contextId][groupId];
        group.id = groupId;
        group.contextId = contextId;
        group.name = name;
        group.creator = msg.sender;
        group.locked = false;
        group.memberCount = 1;

        _memberGroup[contextId][msg.sender] = groupId;
        _groupMembers[contextId][groupId].push(msg.sender);

        emit GroupCreated(contextId, groupId, name, msg.sender);
        emit GroupJoined(contextId, groupId, msg.sender);

        return groupId;
    }

    function joinGroup(uint256 contextId, uint256 groupId) external contextExists(contextId) onlyContextParticipant(contextId) {
        ContextData storage contextItem = _contexts[contextId];
        require(contextItem.contextType == ContextType.RepresentativeElection, "not election context");
        require(contextItem.status == ContextStatus.Grouping, "grouping closed");
        require(_memberGroup[contextId][msg.sender] == 0, "already in group");

        Group storage group = _groups[contextId][groupId];
        require(group.id != 0, "group not found");
        require(!group.locked, "group locked");

        _memberGroup[contextId][msg.sender] = groupId;
        _groupMembers[contextId][groupId].push(msg.sender);
        group.memberCount += 1;

        emit GroupJoined(contextId, groupId, msg.sender);
    }

    function lockContextGroups(uint256 contextId) external contextExists(contextId) {
        ContextData storage contextItem = _contexts[contextId];
        require(contextItem.contextType == ContextType.RepresentativeElection, "not election context");
        require(contextItem.status == ContextStatus.Grouping, "already locked");
        require(msg.sender == owner() || msg.sender == contextItem.creator, "not authorized");
        require(contextItem.groupCount > 0, "no groups");

        for (uint256 groupId = 1; groupId <= contextItem.groupCount; groupId++) {
            if (_groups[contextId][groupId].id != 0) {
                _groups[contextId][groupId].locked = true;
            }
        }

        contextItem.status = ContextStatus.Election;

        emit ContextGroupsLocked(contextId);
    }

    function voteGroupRepresentative(
        uint256 contextId,
        address candidate
    ) external contextExists(contextId) onlyContextParticipant(contextId) {
        ContextData storage contextItem = _contexts[contextId];
        require(contextItem.contextType == ContextType.RepresentativeElection, "not election context");
        require(contextItem.status == ContextStatus.Election, "not in election");

        uint256 groupId = _memberGroup[contextId][msg.sender];
        require(groupId != 0, "not in a group");
        require(_memberGroup[contextId][candidate] == groupId, "candidate not in group");
        require(!_groupVoted[contextId][groupId][msg.sender], "already voted");

        Group storage group = _groups[contextId][groupId];
        require(group.locked, "group not locked");

        _groupVoted[contextId][groupId][msg.sender] = true;
        _groupVoteTally[contextId][groupId][candidate] += 1;
        _groupVoteCount[contextId][groupId] += 1;

        emit RepresentativeVoteCast(contextId, groupId, msg.sender, candidate);
    }

    function finalizeGroupRepresentative(
        uint256 contextId,
        uint256 groupId
    ) external contextExists(contextId) returns (address) {
        ContextData storage contextItem = _contexts[contextId];
        require(contextItem.contextType == ContextType.RepresentativeElection, "not election context");
        require(
            contextItem.status == ContextStatus.Election || contextItem.status == ContextStatus.Completed,
            "not in election"
        );

        Group storage group = _groups[contextId][groupId];
        require(group.id != 0, "group not found");
        require(group.locked, "group not locked");
        require(!group.representativeFinalized, "already finalized");
        require(group.memberCount > 0, "empty group");
        require(_groupVoteCount[contextId][groupId] > 0, "no votes");

        bool canForceFinalize = msg.sender == owner() || msg.sender == contextItem.creator;
        require(_groupVoteCount[contextId][groupId] == group.memberCount || canForceFinalize, "votes incomplete");

        address[] memory members = _groupMembers[contextId][groupId];
        address winner = members[0];
        uint256 winningVotes = _groupVoteTally[contextId][groupId][winner];

        for (uint256 index = 1; index < members.length; index++) {
            address candidate = members[index];
            uint256 candidateVotes = _groupVoteTally[contextId][groupId][candidate];

            if (
                candidateVotes > winningVotes ||
                (candidateVotes == winningVotes && uint160(candidate) < uint160(winner))
            ) {
                winner = candidate;
                winningVotes = candidateVotes;
            }
        }

        group.representative = winner;
        group.representativeFinalized = true;
        contextItem.electedGroupCount += 1;

        if (!_isRepresentative[contextId][winner]) {
            _isRepresentative[contextId][winner] = true;
            _representatives[contextId].push(winner);
        }

        emit RepresentativeFinalized(contextId, groupId, winner);

        if (contextItem.electedGroupCount == contextItem.groupCount) {
            contextItem.status = ContextStatus.Completed;
            emit ContextCompleted(contextId);
        }

        return winner;
    }

    function createProposal(
        uint256 contextId,
        string calldata title,
        string calldata description,
        string calldata proposedPolicyText
    ) external contextExists(contextId) onlyContextParticipant(contextId) returns (uint256) {
        ContextData storage contextItem = _contexts[contextId];
        require(contextItem.contextType == ContextType.ProposalVote, "not proposal context");
        require(contextItem.status == ContextStatus.Proposal, "proposal closed");
        require(bytes(title).length > 0, "title required");
        require(bytes(proposedPolicyText).length > 0, "policy text required");
        require(_proposalCount[contextId] == 0, "proposal already exists");

        uint256 proposalId = 1;
        _proposalCount[contextId] = proposalId;

        Proposal storage proposal = _proposals[contextId][proposalId];
        proposal.id = proposalId;
        proposal.contextId = contextId;
        proposal.title = title;
        proposal.description = description;
        proposal.proposer = msg.sender;
        proposal.proposedPolicyText = proposedPolicyText;

        emit ProposalCreated(contextId, proposalId, msg.sender);

        return proposalId;
    }

    function voteProposal(uint256 contextId, uint256 proposalId, bool support) external contextExists(contextId) onlyContextParticipant(contextId) {
        ContextData storage contextItem = _contexts[contextId];
        require(contextItem.contextType == ContextType.ProposalVote, "not proposal context");
        require(contextItem.status == ContextStatus.Proposal, "proposal closed");
        require(!_proposalVoted[contextId][proposalId][msg.sender], "already voted");

        Proposal storage proposal = _proposals[contextId][proposalId];
        require(proposal.id != 0, "proposal not found");
        require(!proposal.executed, "proposal executed");

        _proposalVoted[contextId][proposalId][msg.sender] = true;

        if (support) {
            proposal.yesVotes += 1;
        } else {
            proposal.noVotes += 1;
        }

        emit ProposalVoteCast(contextId, proposalId, msg.sender, support);
    }

    function executeProposal(uint256 contextId, uint256 proposalId) external contextExists(contextId) returns (bool) {
        ContextData storage contextItem = _contexts[contextId];
        require(contextItem.contextType == ContextType.ProposalVote, "not proposal context");
        require(contextItem.status == ContextStatus.Proposal, "proposal closed");

        Proposal storage proposal = _proposals[contextId][proposalId];
        require(proposal.id != 0, "proposal not found");
        require(!proposal.executed, "proposal executed");

        uint256 totalVotes = proposal.yesVotes + proposal.noVotes;
        bool canForceExecute = msg.sender == owner() || msg.sender == contextItem.creator;
        require(totalVotes == contextItem.participantCount || canForceExecute, "votes incomplete");
        require(proposal.yesVotes > proposal.noVotes, "proposal rejected");

        proposal.executed = true;
        governedBox.updatePolicy(proposal.proposedPolicyText);
        contextItem.status = ContextStatus.Completed;

        emit ProposalExecuted(contextId, proposalId, proposal.proposedPolicyText);
        emit ContextCompleted(contextId);

        return true;
    }

    function getContext(uint256 contextId) external view contextExists(contextId) returns (ContextData memory) {
        return _contexts[contextId];
    }

    function getGroup(uint256 contextId, uint256 groupId) external view contextExists(contextId) returns (Group memory) {
        require(_groups[contextId][groupId].id != 0, "group not found");
        return _groups[contextId][groupId];
    }

    function getProposal(uint256 contextId, uint256 proposalId) external view contextExists(contextId) returns (Proposal memory) {
        require(_proposals[contextId][proposalId].id != 0, "proposal not found");
        return _proposals[contextId][proposalId];
    }

    function getContextParticipants(uint256 contextId) external view contextExists(contextId) returns (address[] memory) {
        return _contextParticipantList[contextId];
    }

    function getGroupMembers(uint256 contextId, uint256 groupId) external view contextExists(contextId) returns (address[] memory) {
        require(_groups[contextId][groupId].id != 0, "group not found");
        return _groupMembers[contextId][groupId];
    }

    function getRepresentatives(uint256 contextId) external view contextExists(contextId) returns (address[] memory) {
        return _representatives[contextId];
    }

    function proposalCountForContext(uint256 contextId) external view contextExists(contextId) returns (uint256) {
        return _proposalCount[contextId];
    }

    function getMemberGroupId(uint256 contextId, address account) external view contextExists(contextId) returns (uint256) {
        return _memberGroup[contextId][account];
    }

    function isContextParticipant(uint256 contextId, address account) external view contextExists(contextId) returns (bool) {
        return _contextParticipants[contextId][account];
    }

    function isRepresentative(uint256 contextId, address account) external view contextExists(contextId) returns (bool) {
        return _isRepresentative[contextId][account];
    }

    function hasVotedInGroup(
        uint256 contextId,
        uint256 groupId,
        address voter
    ) external view contextExists(contextId) returns (bool) {
        return _groupVoted[contextId][groupId][voter];
    }

    function hasVotedOnProposal(
        uint256 contextId,
        uint256 proposalId,
        address voter
    ) external view contextExists(contextId) returns (bool) {
        return _proposalVoted[contextId][proposalId][voter];
    }

    function getGroupCandidateVotes(
        uint256 contextId,
        uint256 groupId,
        address candidate
    ) external view contextExists(contextId) returns (uint256) {
        return _groupVoteTally[contextId][groupId][candidate];
    }

    function getAccountContextState(
        uint256 contextId,
        address account
    ) external view contextExists(contextId) returns (bool registered, bool eligible, uint256 groupId, bool representative) {
        registered = memberRegistry.isMember(account);
        eligible = _contextParticipants[contextId][account];
        groupId = _memberGroup[contextId][account];
        representative = _isRepresentative[contextId][account];
    }

    function _createContext(
        string calldata name,
        string calldata description,
        ContextType contextType,
        uint256 parentContextId,
        uint256 finalRepresentativeTarget,
        address[] memory participants
    ) internal returns (uint256) {
        require(bytes(name).length > 0, "name required");
        require(participants.length > 0, "participants required");
        if (contextType == ContextType.RepresentativeElection) {
            require(finalRepresentativeTarget > 0, "target required");
        }

        contextCount += 1;
        uint256 contextId = contextCount;

        ContextData storage contextItem = _contexts[contextId];
        contextItem.id = contextId;
        contextItem.name = name;
        contextItem.description = description;
        contextItem.contextType = contextType;
        contextItem.parentContextId = parentContextId;
        contextItem.finalRepresentativeTarget = finalRepresentativeTarget;
        contextItem.status = contextType == ContextType.RepresentativeElection
            ? ContextStatus.Grouping
            : ContextStatus.Proposal;
        contextItem.creator = msg.sender;

        _addParticipants(contextId, participants);
        contextItem.participantCount = _contextParticipantList[contextId].length;

        emit ContextCreated(contextId, name, contextType, parentContextId);

        return contextId;
    }

    function _addParticipants(uint256 contextId, address[] memory participants) internal {
        for (uint256 index = 0; index < participants.length; index++) {
            address participant = participants[index];
            require(participant != address(0), "invalid participant");
            require(memberRegistry.isMember(participant), "participant not registered");
            require(!_contextParticipants[contextId][participant], "duplicate participant");

            _contextParticipants[contextId][participant] = true;
            _contextParticipantList[contextId].push(participant);
        }
    }
}

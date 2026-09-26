// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * TrustLedger.sol
 * ─────────────────────────────────────────────────────────────
 * Smart contract for immutable trust score history
 *
 * Records every trust score update on the blockchain.
 * Unlike Firebase which can be edited, blockchain records
 * are permanent — providing a verifiable audit trail.
 *
 * Thesis reference: Zhang et al. [18], Gupta & Sharma [16]
 * ─────────────────────────────────────────────────────────────
 */
contract TrustLedger {

    address public owner;

    constructor() {
        owner = msg.sender;
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "Only owner can call this");
        _;
    }

    // ══════════════════════════════════════════════════════════
    // DATA STRUCTURES
    // ══════════════════════════════════════════════════════════

    struct TrustRecord {
        string  userId;
        uint256 trustScoreX1000;  // trust_score × 1000 (e.g. 0.874 → 874)
        string  trustTier;        // "high", "medium", "low"
        uint256 timestamp;
        string  reason;           // why score changed e.g. "rating_submitted"
    }

    // userId → list of trust score updates
    mapping(string => TrustRecord[]) private trustHistory;

    // userId → latest trust score
    mapping(string => uint256) private latestTrustScore;
    mapping(string => string)  private latestTrustTier;

    uint256 public totalUpdates = 0;

    // ══════════════════════════════════════════════════════════
    // EVENTS
    // ══════════════════════════════════════════════════════════

    event TrustScoreUpdated(
        string indexed userId,
        uint256 trustScoreX1000,
        string  trustTier,
        uint256 timestamp
    );

    // ══════════════════════════════════════════════════════════
    // WRITE FUNCTIONS
    // ══════════════════════════════════════════════════════════

    /**
     * Record a trust score update on the blockchain.
     * Called by FastAPI every time the trust model recalculates a score.
     *
     * @param userId           Firebase UID
     * @param trustScoreX1000  trust_score × 1000 (avoids decimals)
     *                         e.g. 0.874 → 874, 0.5 → 500
     * @param trustTier        "high", "medium", or "low"
     * @param reason           why the score was updated
     */
    function recordTrustUpdate(
        string memory userId,
        uint256 trustScoreX1000,
        string memory trustTier,
        string memory reason
    ) external onlyOwner {
        require(bytes(userId).length > 0, "User ID cannot be empty");
        require(
            trustScoreX1000 <= 1000,
            "Trust score cannot exceed 1.0 (1000)"
        );

        TrustRecord memory record = TrustRecord({
            userId:           userId,
            trustScoreX1000:  trustScoreX1000,
            trustTier:        trustTier,
            timestamp:        block.timestamp,
            reason:           reason
        });

        trustHistory[userId].push(record);
        latestTrustScore[userId] = trustScoreX1000;
        latestTrustTier[userId]  = trustTier;
        totalUpdates++;

        emit TrustScoreUpdated(
            userId, trustScoreX1000, trustTier, block.timestamp
        );
    }

    // ══════════════════════════════════════════════════════════
    // READ FUNCTIONS
    // ══════════════════════════════════════════════════════════

    /**
     * Get the latest trust score for a user.
     * Returns score × 1000 (divide by 1000 in Python to get 0.0–1.0)
     */
    function getLatestTrustScore(string memory userId)
        external view
        returns (uint256 scoreX1000, string memory tier)
    {
        if (trustHistory[userId].length == 0) {
            return (500, "medium"); // default for new users
        }
        return (latestTrustScore[userId], latestTrustTier[userId]);
    }

    /**
     * Get full trust score history for a user.
     * Shows how trust evolved over time — thesis Figure 4.x
     */
    function getTrustHistory(string memory userId)
        external view
        returns (
            uint256[] memory scores,
            string[]  memory tiers,
            uint256[] memory timestamps,
            string[]  memory reasons
        )
    {
        TrustRecord[] memory history = trustHistory[userId];
        uint256 count = history.length;

        scores     = new uint256[](count);
        tiers      = new string[](count);
        timestamps = new uint256[](count);
        reasons    = new string[](count);

        for (uint256 i = 0; i < count; i++) {
            scores[i]     = history[i].trustScoreX1000;
            tiers[i]      = history[i].trustTier;
            timestamps[i] = history[i].timestamp;
            reasons[i]    = history[i].reason;
        }

        return (scores, tiers, timestamps, reasons);
    }

    /**
     * Get total number of trust updates for a user.
     */
    function getTrustUpdateCount(string memory userId)
        external view returns (uint256)
    {
        return trustHistory[userId].length;
    }
}

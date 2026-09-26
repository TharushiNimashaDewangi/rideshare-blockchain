// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * RideRecord.sol
 * ─────────────────────────────────────────────────────────────
 * Smart contract for immutable P2P ride-sharing records
 *
 * Research: A Trust-Aware Hybrid Architecture for
 *           Non-Commercial Peer-to-Peer Ride-Sharing
 * Student:  K.T.N. Dewangi | 258216F | University of Moratuwa
 * Supervisor: Prof. Indika Perera
 *
 * What this contract does:
 *   - Records every completed ride on the blockchain
 *   - Stores ratings immutably — cannot be changed after submission
 *   - Prevents fake ratings — trip must exist before rating accepted
 *   - Provides tamper-proof audit trail for trust score computation
 *
 * Thesis reference: Gupta & Sharma [16], Zhang et al. [36]
 * ─────────────────────────────────────────────────────────────
 */
contract RideRecord {

    // ── Owner ─────────────────────────────────────────────────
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

    struct Ride {
        string  rideId;          // Firestore document ID
        string  driverId;        // Firebase UID of driver
        string  passengerId;     // Firebase UID of passenger
        string  fromLocation;    // Origin location name
        string  toLocation;      // Destination location name
        uint256 timestamp;       // Unix timestamp of ride
        uint256 costLkr;         // Total cost in LKR (× 100 for decimals)
        bool    completed;       // true = ride completed
        bool    exists;          // for existence check
    }

    struct Rating {
        string  rideId;          // which ride this rating is for
        string  fromUserId;      // who gave the rating
        string  toUserId;        // who received the rating
        uint8   stars;           // 1–5 stars
        string  comment;         // written feedback text
        uint256 timestamp;       // when rating was submitted
        bool    exists;          // for duplicate prevention
    }

    // ══════════════════════════════════════════════════════════
    // STORAGE
    // ══════════════════════════════════════════════════════════

    // rideId → Ride
    mapping(string => Ride) private rides;

    // rideId + fromUserId → Rating (prevents duplicate ratings)
    mapping(string => Rating) private ratings;

    // userId → list of rideIds they participated in
    mapping(string => string[]) private userRideIds;

    // userId → list of rating keys they received
    mapping(string => string[]) private userRatingKeys;

    // Total counts
    uint256 public totalRides   = 0;
    uint256 public totalRatings = 0;

    // ══════════════════════════════════════════════════════════
    // EVENTS — emitted when data is written
    // Thesis note: events are stored in transaction logs
    // and can be read without consuming gas
    // ══════════════════════════════════════════════════════════

    event RideRecorded(
        string  indexed rideId,
        string  driverId,
        string  passengerId,
        uint256 timestamp
    );

    event RatingSubmitted(
        string  indexed rideId,
        string  fromUserId,
        string  indexed toUserId,
        uint8   stars,
        uint256 timestamp
    );

    // ══════════════════════════════════════════════════════════
    // WRITE FUNCTIONS
    // ══════════════════════════════════════════════════════════

    /**
     * Record a completed ride on the blockchain.
     * Called by FastAPI after both driver and passenger confirm completion.
     *
     * @param rideId        Firestore document ID
     * @param driverId      Firebase UID of driver
     * @param passengerId   Firebase UID of passenger
     * @param fromLocation  Origin name
     * @param toLocation    Destination name
     * @param costLkr       Cost in LKR multiplied by 100 (e.g. 800.50 → 80050)
     */
    function recordRide(
        string memory rideId,
        string memory driverId,
        string memory passengerId,
        string memory fromLocation,
        string memory toLocation,
        uint256 costLkr
    ) external onlyOwner {
        require(!rides[rideId].exists, "Ride already recorded");
        require(bytes(rideId).length > 0, "Ride ID cannot be empty");
        require(bytes(driverId).length > 0, "Driver ID cannot be empty");
        require(bytes(passengerId).length > 0, "Passenger ID cannot be empty");

        rides[rideId] = Ride({
            rideId:       rideId,
            driverId:     driverId,
            passengerId:  passengerId,
            fromLocation: fromLocation,
            toLocation:   toLocation,
            timestamp:    block.timestamp,
            costLkr:      costLkr,
            completed:    true,
            exists:       true
        });

        // Track which rides each user participated in
        userRideIds[driverId].push(rideId);
        userRideIds[passengerId].push(rideId);

        totalRides++;

        emit RideRecorded(rideId, driverId, passengerId, block.timestamp);
    }

    /**
     * Submit an immutable rating for a completed ride.
     * Prevents: duplicate ratings, ratings without a completed ride,
     *           self-ratings, and invalid star values.
     *
     * @param rideId      Which ride is being rated
     * @param fromUserId  Who is giving the rating
     * @param toUserId    Who is receiving the rating
     * @param stars       Rating 1–5
     * @param comment     Written feedback text
     */
    function submitRating(
        string memory rideId,
        string memory fromUserId,
        string memory toUserId,
        uint8 stars,
        string memory comment
    ) external onlyOwner {
        // Ride must exist before rating is accepted
        require(rides[rideId].exists, "Ride not found on blockchain");
        require(rides[rideId].completed, "Ride not completed");

        // Validate star rating
        require(stars >= 1 && stars <= 5, "Stars must be between 1 and 5");

        // Prevent self-rating
        require(
            keccak256(bytes(fromUserId)) != keccak256(bytes(toUserId)),
            "Cannot rate yourself"
        );

        // Prevent duplicate rating (one rating per ride per direction)
        string memory ratingKey = string(
            abi.encodePacked(rideId, "_", fromUserId)
        );
        require(!ratings[ratingKey].exists, "Rating already submitted");

        // Verify rater was part of this ride
        Ride memory ride = rides[rideId];
        bool isDriver    = keccak256(bytes(fromUserId)) ==
                           keccak256(bytes(ride.driverId));
        bool isPassenger = keccak256(bytes(fromUserId)) ==
                           keccak256(bytes(ride.passengerId));
        require(
            isDriver || isPassenger,
            "Rater was not part of this ride"
        );

        // Store rating immutably
        ratings[ratingKey] = Rating({
            rideId:     rideId,
            fromUserId: fromUserId,
            toUserId:   toUserId,
            stars:      stars,
            comment:    comment,
            timestamp:  block.timestamp,
            exists:     true
        });

        userRatingKeys[toUserId].push(ratingKey);
        totalRatings++;

        emit RatingSubmitted(
            rideId, fromUserId, toUserId, stars, block.timestamp
        );
    }

    // ══════════════════════════════════════════════════════════
    // READ FUNCTIONS — free to call (no gas cost)
    // ══════════════════════════════════════════════════════════

    /**
     * Check if a ride exists on the blockchain.
     */
    function rideExists(string memory rideId)
        external view returns (bool)
    {
        return rides[rideId].exists;
    }

    /**
     * Get full ride details.
     */
    function getRide(string memory rideId)
        external view
        returns (
            string memory driverId,
            string memory passengerId,
            string memory fromLocation,
            string memory toLocation,
            uint256 timestamp,
            uint256 costLkr,
            bool completed
        )
    {
        require(rides[rideId].exists, "Ride not found");
        Ride memory r = rides[rideId];
        return (
            r.driverId,
            r.passengerId,
            r.fromLocation,
            r.toLocation,
            r.timestamp,
            r.costLkr,
            r.completed
        );
    }

    /**
     * Get all ratings received by a specific user.
     * Used by FastAPI to compute verified trust score inputs.
     */
    function getUserRatings(string memory userId)
        external view
        returns (
            uint8[]   memory stars,
            string[]  memory comments,
            uint256[] memory timestamps
        )
    {
        string[] memory keys = userRatingKeys[userId];
        uint256 count = keys.length;

        stars      = new uint8[](count);
        comments   = new string[](count);
        timestamps = new uint256[](count);

        for (uint256 i = 0; i < count; i++) {
            Rating memory r = ratings[keys[i]];
            stars[i]      = r.stars;
            comments[i]   = r.comment;
            timestamps[i] = r.timestamp;
        }

        return (stars, comments, timestamps);
    }

    /**
     * Get total completed trips for a user.
     * Used as completed_trips feature in trust model.
     */
    function getUserTripCount(string memory userId)
        external view returns (uint256)
    {
        return userRideIds[userId].length;
    }

    /**
     * Get average star rating for a user from blockchain.
     * Returns rating × 100 (e.g. 4.6 stars → 460) to avoid decimals.
     */
    function getUserAverageRating(string memory userId)
        external view returns (uint256 avgRatingX100, uint256 ratingCount)
    {
        string[] memory keys = userRatingKeys[userId];
        ratingCount = keys.length;

        if (ratingCount == 0) {
            return (400, 0); // default 4.0 for new users
        }

        uint256 total = 0;
        for (uint256 i = 0; i < ratingCount; i++) {
            total += ratings[keys[i]].stars;
        }

        avgRatingX100 = (total * 100) / ratingCount;
        return (avgRatingX100, ratingCount);
    }

    /**
     * Check if a rating already exists (duplicate prevention).
     */
    function ratingExists(
        string memory rideId,
        string memory fromUserId
    ) external view returns (bool) {
        string memory key = string(
            abi.encodePacked(rideId, "_", fromUserId)
        );
        return ratings[key].exists;
    }
}

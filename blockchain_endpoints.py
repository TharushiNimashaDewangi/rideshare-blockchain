# blockchain_endpoints.py
# ─────────────────────────────────────────────────────────────
# Add these endpoints to your existing main.py
# Copy and paste after the /shapley/calculate endpoint
# ─────────────────────────────────────────────────────────────

from pydantic import BaseModel
from blockchain_service import blockchain

# ── Schemas ───────────────────────────────────────────────────

class RecordRideRequest(BaseModel):
    ride_id:       str
    driver_id:     str
    passenger_id:  str
    from_location: str
    to_location:   str
    cost_lkr:      float

    class Config:
        json_schema_extra = {
            "example": {
                "ride_id":       "firestore_doc_id_abc123",
                "driver_id":     "firebase_uid_amali",
                "passenger_id":  "firebase_uid_kasun",
                "from_location": "Colombo Fort",
                "to_location":   "Kelaniya",
                "cost_lkr":      800.0
            }
        }

class SubmitRatingRequest(BaseModel):
    ride_id:      str
    from_user_id: str
    to_user_id:   str
    stars:        int
    comment:      str = ""

    class Config:
        json_schema_extra = {
            "example": {
                "ride_id":      "firestore_doc_id_abc123",
                "from_user_id": "firebase_uid_kasun",
                "to_user_id":   "firebase_uid_amali",
                "stars":        5,
                "comment":      "Safe driver, very punctual and friendly"
            }
        }

class RecordTrustRequest(BaseModel):
    user_id:     str
    trust_score: float
    trust_tier:  str
    reason:      str = "rating_submitted"

# ── Endpoints ─────────────────────────────────────────────────

@app.get("/blockchain/status")
async def blockchain_status():
    """
    Check if blockchain is connected and contracts are deployed.
    Use this to verify Ganache is running before demo.
    """
    return {
        "connected":       blockchain.is_connected,
        "ganache_url":     "http://127.0.0.1:7545",
        "total_rides":     blockchain.ride_contract.functions.totalRides().call()
                           if blockchain.is_connected else 0,
        "total_ratings":   blockchain.ride_contract.functions.totalRatings().call()
                           if blockchain.is_connected else 0,
        "total_trust_updates": blockchain.trust_contract.functions.totalUpdates().call()
                               if blockchain.is_connected else 0,
    }


@app.post("/blockchain/record-ride")
async def record_ride_on_blockchain(req: RecordRideRequest):
    """
    Record a completed ride on the blockchain.
    Called after ride is confirmed complete by both parties.
    Creates an immutable record — cannot be altered or deleted.
    Reference: Gupta & Sharma [16], Tuma & Deters [10]
    """
    result = blockchain.record_ride(
        ride_id=       req.ride_id,
        driver_id=     req.driver_id,
        passenger_id=  req.passenger_id,
        from_location= req.from_location,
        to_location=   req.to_location,
        cost_lkr=      req.cost_lkr,
    )
    if not result.get("success"):
        raise HTTPException(
            status_code=500,
            detail=f"Blockchain write failed: {result.get('reason')}"
        )
    return result


@app.post("/blockchain/submit-rating")
async def submit_rating_on_blockchain(req: SubmitRatingRequest):
    """
    Submit an immutable rating on the blockchain.
    Validates that:
      - The ride exists on the blockchain
      - The rater participated in the ride
      - No duplicate rating exists
    Reference: Hawlitschek et al. [42] — prevents fake review manipulation
    """
    if not 1 <= req.stars <= 5:
        raise HTTPException(
            status_code=400,
            detail="Stars must be between 1 and 5"
        )

    result = blockchain.submit_rating(
        ride_id=      req.ride_id,
        from_user_id= req.from_user_id,
        to_user_id=   req.to_user_id,
        stars=        req.stars,
        comment=      req.comment,
    )
    if not result.get("success"):
        raise HTTPException(
            status_code=500,
            detail=f"Rating submission failed: {result.get('reason')}"
        )
    return result


@app.post("/blockchain/record-trust")
async def record_trust_on_blockchain(req: RecordTrustRequest):
    """
    Record a trust score update on the TrustLedger blockchain.
    Creates immutable audit trail of trust score evolution.
    Reference: Zhang et al. [18] — blockchain trust transparency
    """
    result = blockchain.record_trust_update(
        user_id=    req.user_id,
        trust_score=req.trust_score,
        trust_tier= req.trust_tier,
        reason=     req.reason,
    )
    if not result.get("success"):
        raise HTTPException(
            status_code=500,
            detail=f"Trust record failed: {result.get('reason')}"
        )
    return result


@app.get("/blockchain/verified-inputs/{user_id}")
async def get_verified_trust_inputs(user_id: str):
    """
    Get blockchain-verified trust model inputs for a user.
    These values come directly from the immutable blockchain record
    and cannot be manipulated — used as ground truth for trust model.
    Returns: avg_rating, completed_trips, rating_count
    """
    result = blockchain.get_verified_trust_inputs(user_id)
    return result


@app.get("/blockchain/trust-history/{user_id}")
async def get_trust_history(user_id: str):
    """
    Get full trust score history from blockchain.
    Shows how a user's trust score evolved over time.
    Use in Flutter profile screen to show trust trend.
    """
    history = blockchain.get_trust_history(user_id)
    return {
        "user_id": user_id,
        "history": history,
        "count":   len(history),
    }


@app.get("/blockchain/verify-ride/{ride_id}")
async def verify_ride_on_blockchain(ride_id: str):
    """
    Check if a ride is recorded on the blockchain.
    Used by Flutter to show the verified badge.
    """
    verified = blockchain.is_ride_on_blockchain(ride_id)
    return {
        "ride_id":  ride_id,
        "verified": verified,
        "message":  "Ride is recorded on blockchain — tamper-proof" if verified
                    else "Ride not found on blockchain",
    }

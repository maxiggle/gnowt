package vault

import (
	"chain"
	"chain/banker"
	"strings"
	"testing"
	"time"

	"gno.land/p/nt/avl/v0"
	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

const dailyLimitInUgnot = 100

var (
	owner        = testutils.TestAddress("owner")
	guardian     = testutils.TestAddress("guardian")
	newGuardian  = testutils.TestAddress("newGuardian")
	recipient    = testutils.TestAddress("recipient")
	stranger     = testutils.TestAddress("stranger")
	vaultAddress = chain.PackageAddress("gno.land/r/gnowt/vault/v1")
)

// openFundedVault starts each test from one vault holding depositInUgnot.
// SetRealm only sets the caller for the function that calls it, so each
// test then sets its own caller.
func openFundedVault(cur realm, depositInUgnot int64) {
	vaults = avl.Tree{}
	testing.IssueCoins(vaultAddress, chain.Coins{{"ugnot", depositInUgnot}})
	testing.SetRealm(testing.NewUserRealm(owner))
	OpenVault(cross(cur), guardian, dailyLimitInUgnot)
	testing.SetOriginSend(chain.Coins{{"ugnot", depositInUgnot}})
	Deposit(cross(cur))
	testing.SetOriginSend(nil)
}

// advanceTime moves block time forward; each skipped block is 5 seconds.
func advanceTime(duration time.Duration) {
	testing.SkipHeights(int64(duration / (5 * time.Second)))
}

func ugnotBalanceOf(holder address) int64 {
	return banker.NewReadonlyBanker().GetCoins(holder).AmountOf("ugnot")
}

func TestOpenVaultRejectsBadRules(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))

	uassert.AbortsWithMessage(t, cur, ErrVaultExists.Error(), func() {
		OpenVault(cross(cur), guardian, dailyLimitInUgnot)
	})
	testing.SetRealm(testing.NewUserRealm(stranger))
	uassert.AbortsWithMessage(t, cur, ErrInvalidGuardian.Error(), func() {
		OpenVault(cross(cur), stranger, dailyLimitInUgnot)
	})
	uassert.AbortsWithMessage(t, cur, ErrInvalidGuardian.Error(), func() {
		OpenVault(cross(cur), address(""), dailyLimitInUgnot)
	})
	uassert.AbortsWithMessage(t, cur, ErrInvalidDailyLimit.Error(), func() {
		OpenVault(cross(cur), guardian, 0)
	})
}

func TestDepositAddsSentUgnot(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))

	uassert.Equal(t, int64(1000), BalanceInUgnot(owner))

	testing.SetOriginSend(chain.Coins{{"foo", 5}})
	uassert.AbortsWithMessage(t, cur, ErrOnlyUgnotAccepted.Error(), func() {
		Deposit(cross(cur))
	})
	testing.SetOriginSend(nil)
	uassert.AbortsWithMessage(t, cur, ErrOnlyUgnotAccepted.Error(), func() {
		Deposit(cross(cur))
	})
	testing.SetRealm(testing.NewUserRealm(stranger))
	testing.SetOriginSend(chain.Coins{{"ugnot", 5}})
	uassert.AbortsWithMessage(t, cur, ErrVaultNotFound.Error(), func() {
		Deposit(cross(cur))
	})
	testing.SetOriginSend(nil)
}

func TestDepositRejectsCallsThroughAnotherRealm(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/test/middleman"))
	testing.SetOriginSend(chain.Coins{{"ugnot", 5}})

	uassert.AbortsWithMessage(t, cur, ErrUserCallRequired.Error(), func() {
		Deposit(cross(cur))
	})
	testing.SetOriginSend(nil)
}

func TestWithdrawPaysWithinDailyLimit(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))
	recipientBalanceBefore := ugnotBalanceOf(recipient)

	Withdraw(cross(cur), recipient, 60)

	uassert.Equal(t, recipientBalanceBefore+60, ugnotBalanceOf(recipient))
	uassert.Equal(t, int64(940), BalanceInUgnot(owner))
	uassert.Equal(t, int64(40), RemainingDailyLimitInUgnot(owner))
	uassert.AbortsWithMessage(t, cur, ErrDailyLimitExceeded.Error(), func() {
		Withdraw(cross(cur), recipient, 41)
	})
}

func TestWithdrawRejectsBadRequests(cur realm, t *testing.T) {
	openFundedVault(cur, 50)
	testing.SetRealm(testing.NewUserRealm(owner))

	uassert.AbortsWithMessage(t, cur, ErrInsufficientBalance.Error(), func() {
		Withdraw(cross(cur), recipient, 51)
	})
	uassert.AbortsWithMessage(t, cur, ErrInvalidAmount.Error(), func() {
		Withdraw(cross(cur), recipient, 0)
	})
	uassert.AbortsWithMessage(t, cur, ErrInvalidRecipient.Error(), func() {
		Withdraw(cross(cur), address("g1notanaddress"), 1)
	})
}

func TestDailyLimitCountsARolling24Hours(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))

	Withdraw(cross(cur), recipient, dailyLimitInUgnot)
	advanceTime(12 * time.Hour)
	uassert.AbortsWithMessage(t, cur, ErrDailyLimitExceeded.Error(), func() {
		Withdraw(cross(cur), recipient, 1)
	})
	advanceTime(12*time.Hour + 5*time.Second)

	Withdraw(cross(cur), recipient, dailyLimitInUgnot)
	uassert.Equal(t, int64(800), BalanceInUgnot(owner))
	uassert.Equal(t, 1, len(findVault(owner).recentSpends))
}

func TestGuardianApprovalPaysALargeWithdrawal(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))
	recipientBalanceBefore := ugnotBalanceOf(recipient)
	withdrawalID := RequestWithdrawal(cross(cur), recipient, 500)

	uassert.AbortsWithMessage(t, cur, ErrNotGuardian.Error(), func() {
		ApproveWithdrawal(cross(cur), owner, withdrawalID)
	})
	testing.SetRealm(testing.NewUserRealm(stranger))
	uassert.AbortsWithMessage(t, cur, ErrNotGuardian.Error(), func() {
		ApproveWithdrawal(cross(cur), owner, withdrawalID)
	})
	testing.SetRealm(testing.NewUserRealm(guardian))
	ApproveWithdrawal(cross(cur), owner, withdrawalID)

	uassert.Equal(t, recipientBalanceBefore+500, ugnotBalanceOf(recipient))
	uassert.Equal(t, int64(500), BalanceInUgnot(owner))
	uassert.Equal(t, int64(dailyLimitInUgnot), RemainingDailyLimitInUgnot(owner))
	uassert.AbortsWithMessage(t, cur, ErrWithdrawalNotFound.Error(), func() {
		ApproveWithdrawal(cross(cur), owner, withdrawalID)
	})
}

func TestCancelledWithdrawalCannotBeApproved(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))
	withdrawalID := RequestWithdrawal(cross(cur), recipient, 500)

	CancelWithdrawal(cross(cur), withdrawalID)

	testing.SetRealm(testing.NewUserRealm(guardian))
	uassert.AbortsWithMessage(t, cur, ErrWithdrawalNotFound.Error(), func() {
		ApproveWithdrawal(cross(cur), owner, withdrawalID)
	})
}

func TestApprovalRechecksTheBalance(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))
	withdrawalID := RequestWithdrawal(cross(cur), recipient, 950)
	Withdraw(cross(cur), recipient, dailyLimitInUgnot)

	testing.SetRealm(testing.NewUserRealm(guardian))
	uassert.AbortsWithMessage(t, cur, ErrInsufficientBalance.Error(), func() {
		ApproveWithdrawal(cross(cur), owner, withdrawalID)
	})
}

func TestGuardianApprovesARuleChange(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))
	ProposeRuleChange(cross(cur), newGuardian, 500)

	uassert.AbortsWithMessage(t, cur, ErrNotGuardian.Error(), func() {
		ApproveRuleChange(cross(cur), owner, newGuardian, 500)
	})
	testing.SetRealm(testing.NewUserRealm(guardian))
	uassert.AbortsWithMessage(t, cur, ErrRuleChangeMismatched.Error(), func() {
		ApproveRuleChange(cross(cur), owner, newGuardian, 5000)
	})
	ApproveRuleChange(cross(cur), owner, newGuardian, 500)

	uassert.Equal(t, int64(500), RemainingDailyLimitInUgnot(owner))
	testing.SetRealm(testing.NewUserRealm(owner))
	withdrawalID := RequestWithdrawal(cross(cur), recipient, 600)
	testing.SetRealm(testing.NewUserRealm(guardian))
	uassert.AbortsWithMessage(t, cur, ErrNotGuardian.Error(), func() {
		ApproveWithdrawal(cross(cur), owner, withdrawalID)
	})
	testing.SetRealm(testing.NewUserRealm(newGuardian))
	ApproveWithdrawal(cross(cur), owner, withdrawalID)
}

func TestRuleChangeNeedsAProposal(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))
	testing.SetRealm(testing.NewUserRealm(guardian))

	uassert.AbortsWithMessage(t, cur, ErrNoRuleChangePending.Error(), func() {
		ApproveRuleChange(cross(cur), owner, newGuardian, 500)
	})
}

func TestRender(cur realm, t *testing.T) {
	openFundedVault(cur, 1000)
	testing.SetRealm(testing.NewUserRealm(owner))
	RequestWithdrawal(cross(cur), recipient, 500)
	ProposeRuleChange(cross(cur), newGuardian, 500)

	uassert.True(t, strings.Contains(Render(""), "Open vaults: 1"))
	vaultPage := Render(owner.String())
	uassert.True(t, strings.Contains(vaultPage, "| Balance | 1000 ugnot |"), vaultPage)
	uassert.True(t, strings.Contains(vaultPage, "| Left in the last 24 hours | 100 ugnot |"), vaultPage)
	uassert.True(t, strings.Contains(vaultPage, "| 1 | "+recipient.String()+" | 500 ugnot |"), vaultPage)
	uassert.True(t, strings.Contains(vaultPage, "New guardian "+newGuardian.String()), vaultPage)
	uassert.True(t, strings.Contains(Render(stranger.String()), "Vault not found"))
}

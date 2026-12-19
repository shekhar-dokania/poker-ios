import ClubPokerCore
import SwiftUI

struct ClubMembersSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let club: ClubSummary
    var embedded: Bool = false
    var onPendingCountChanged: (Int) -> Void = { _ in }
    let onDismiss: () -> Void

    @State private var loading: Bool = true
    @State private var members: [ClubMemberView] = []
    @State private var pendingRequests: [ClubMemberView] = []
    @State private var errorMessage: String?
    @State private var busyUserId: Int64?
    @State private var removeTarget: ClubMemberView?
    @State private var roleChangeTarget: ClubMemberView?

    var body: some View {
        Group {
            if embedded {
                membersContent
            } else {
                NavigationStack {
                    membersContent
                        .navigationTitle("\(club.name) — Members")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close", action: onDismiss)
                                    .foregroundColor(PokerColors.textMuted)
                            }
                            ToolbarItem(placement: .topBarTrailing) {
                                Button {
                                    Task { await loadRosterAsync() }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .foregroundColor(PokerColors.gold)
                                }
                                .disabled(loading)
                            }
                        }
                }
                .presentationDetents([.large])
            }
        }
        .task(id: club.clubId) {
            await loadRosterAsync()
        }
        .onChange(of: pendingRequests.count) { _, newCount in
            onPendingCountChanged(newCount)
        }
            .alert(
                "Remove \(removeTarget?.nickname ?? "Member")?",
                isPresented: Binding(
                    get: { removeTarget != nil },
                    set: { presented in
                        if !presented { removeTarget = nil }
                    }
                ),
                presenting: removeTarget
            ) { target in
                Button("Cancel", role: .cancel) {
                    removeTarget = nil
                }
                Button("Remove", role: .destructive) {
                    removeMember(target)
                }
            } message: { target in
                Text("Removing \(target.nickname) will revoke their access to \(club.name) and stand them up from any active club table.")
            }
            .alert(
                (roleChangeTarget?.role.caseInsensitiveCompare("Manager") == .orderedSame)
                    ? "Revoke Manager Role?"
                    : "Appoint \(roleChangeTarget?.nickname ?? "Member") as Manager?",
                isPresented: Binding(
                    get: { roleChangeTarget != nil },
                    set: { presented in
                        if !presented { roleChangeTarget = nil }
                    }
                ),
                presenting: roleChangeTarget
            ) { target in
                let isCurrentlyManager = target.role.caseInsensitiveCompare("Manager") == .orderedSame
                Button("Cancel", role: .cancel) {
                    roleChangeTarget = nil
                }
                Button(
                    isCurrentlyManager ? "Revoke Manager" : "Make Manager",
                    role: isCurrentlyManager ? .destructive : nil
                ) {
                    toggleManagerRole(target, revoke: isCurrentlyManager)
                }
            } message: { target in
                let isCurrentlyManager = target.role.caseInsensitiveCompare("Manager") == .orderedSame
                Text(
                    isCurrentlyManager
                        ? "\(target.nickname) will become a regular club member and will no longer manage tables, members, or ledger exports in \(club.name)."
                        : "Managers can launch and moderate tables (using owner credits), approve or remove regular members, and view the club ledger. They cannot delete the club, appoint other managers, fund hosting credits, or close ledger cycles."
                )
            }
    }

    private var membersContent: some View {
        VStack(spacing: 0) {
            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.errorTint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(PokerColors.crimsonFold.opacity(0.2))
            }

            if loading && members.isEmpty && pendingRequests.isEmpty {
                Spacer()
                ProgressView()
                    .tint(PokerColors.gold)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if !pendingRequests.isEmpty {
                            Text("Pending Join Requests (\(pendingRequests.count))")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(PokerColors.gold)
                                .padding(.top, 4)

                            ForEach(pendingRequests, id: \.userId) { req in
                                pendingRequestRow(req)
                            }
                        }

                        Text("Active Members (\(members.count))")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                            .padding(.top, 4)

                        ForEach(members, id: \.userId) { member in
                            activeMemberRow(member)
                        }
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(16)
                }
            }
        }
        .background((embedded ? PokerColors.deepBg : PokerColors.surfaceDark).ignoresSafeArea())
    }

    private func pendingRequestRow(_ req: ClubMemberView) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(req.nickname)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                Text("Pending approval")
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
            }
            Spacer()
            HStack(spacing: 6) {
                Button {
                    approveRequest(req)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                        Text("Approve")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(PokerColors.emeraldAction)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(busyUserId != nil)

                Button {
                    rejectRequest(req)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(PokerColors.crimsonFold)
                        .frame(width: 32, height: 32)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(PokerColors.textMuted.opacity(0.3), lineWidth: 1)
                        )
                }
                .disabled(busyUserId != nil)
            }
        }
        .padding(12)
        .background(PokerColors.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
        )
    }

    private func activeMemberRow(_ member: ClubMemberView) -> some View {
        let isTargetOwner = member.role.caseInsensitiveCompare("Owner") == .orderedSame
        let isTargetManager = member.role.caseInsensitiveCompare("Manager") == .orderedSame
        let canChangeRole = club.isOwner &&
            member.userId != session.userId &&
            !isTargetOwner
        let canRemove = member.userId != session.userId &&
            !isTargetOwner &&
            (club.isOwner || (club.isManager && !isTargetManager))

        return HStack(spacing: 8) {
            PokerAvatarBadge(
                avatarId: member.avatarId,
                displayName: member.nickname,
                size: 34
            )
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(member.nickname)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PokerColors.textPrimary)
                    Text(member.role)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(
                            isTargetOwner ? PokerColors.gold :
                                (isTargetManager ? PokerColors.signalGood : PokerColors.textMuted)
                        )
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            isTargetOwner ? PokerColors.goldSoft :
                                (isTargetManager ? Color(argb: 0x331D8A5E) : PokerColors.surfaceDark)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            Spacer()
            if canChangeRole {
                Button {
                    roleChangeTarget = member
                } label: {
                    Text(isTargetManager ? "Revoke Mgr" : "Make Mgr")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(isTargetManager ? PokerColors.textMuted : PokerColors.gold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(isTargetManager ? Color(hex: 0x1E2D26) : PokerColors.goldSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(
                                    isTargetManager ? PokerColors.textMuted.opacity(0.35) : PokerColors.gold.opacity(0.65),
                                    lineWidth: 1
                                )
                        )
                }
                .disabled(busyUserId != nil)
            }
            if canRemove {
                Button {
                    removeTarget = member
                } label: {
                    Image(systemName: "person.fill.xmark")
                        .font(.system(size: 15))
                        .foregroundColor(PokerColors.crimsonFold)
                        .frame(width: 32, height: 32)
                }
                .disabled(busyUserId != nil)
                .accessibilityLabel("Remove member")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func loadRosterAsync() async {
        loading = true
        errorMessage = nil
        let res = await api.listClubMembers(serverUrl: session.serverUrl, token: session.accessToken, clubId: club.clubId)
        switch res {
        case let .success(resp):
            members = resp.members
            pendingRequests = resp.pendingRequests
        case let .failure(err):
            errorMessage = err.localizedDescription.isEmpty ? "Failed to load members" : err.localizedDescription
        }
        loading = false
    }

    private func approveRequest(_ req: ClubMemberView) {
        Task {
            busyUserId = req.userId
            let res = await api.approveClubRequest(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: club.clubId,
                targetUserId: req.userId
            )
            busyUserId = nil
            switch res {
            case .success:
                await loadRosterAsync()
            case let .failure(err):
                errorMessage = err.localizedDescription
            }
        }
    }

    private func rejectRequest(_ req: ClubMemberView) {
        Task {
            busyUserId = req.userId
            let res = await api.rejectClubRequest(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: club.clubId,
                targetUserId: req.userId
            )
            busyUserId = nil
            switch res {
            case .success:
                await loadRosterAsync()
            case let .failure(err):
                errorMessage = err.localizedDescription
            }
        }
    }

    private func removeMember(_ member: ClubMemberView) {
        Task {
            removeTarget = nil
            busyUserId = member.userId
            let res = await api.removeClubMember(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: club.clubId,
                targetUserId: member.userId
            )
            busyUserId = nil
            switch res {
            case .success:
                await loadRosterAsync()
            case let .failure(err):
                errorMessage = err.localizedDescription
            }
        }
    }

    private func toggleManagerRole(_ member: ClubMemberView, revoke: Bool) {
        Task {
            roleChangeTarget = nil
            busyUserId = member.userId
            let res = revoke
                ? await api.revokeClubManager(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    clubId: club.clubId,
                    targetUserId: member.userId
                )
                : await api.appointClubManager(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    clubId: club.clubId,
                    targetUserId: member.userId
                )
            busyUserId = nil
            switch res {
            case .success:
                await loadRosterAsync()
            case let .failure(err):
                errorMessage = err.localizedDescription
            }
        }
    }
}

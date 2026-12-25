import ClubPokerCore
import SwiftUI

struct ClubMembersSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let club: ClubSummary
    var embedded: Bool = false
    var onPendingCountChanged: (Int) -> Void = { _ in }
    var onOwnNicknameChanged: (String) -> Void = { _ in }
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
                VStack(spacing: 0) {
                    SheetHeaderBar(
                        title: "\(club.name) — Members",
                        onDismiss: onDismiss
                    ) {
                        Button {
                            Task { await loadRosterAsync() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .foregroundColor(PokerColors.gold)
                        }
                        .disabled(loading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                    .padding(.bottom, 10)
                    .background(PokerColors.sheetBg)

                    PokerHairlineDivider()

                    membersContent
                }
                .background(PokerColors.sheetBg.ignoresSafeArea())
                .pokerSheetChrome()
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
                            PokerSectionHeader(
                                title: "Pending Join Requests",
                                systemImage: "person.badge.clock",
                                badgeText: "\(pendingRequests.count)"
                            )
                            .padding(.top, 4)

                            ForEach(pendingRequests, id: \.userId) { req in
                                pendingRequestRow(req)
                            }
                        }

                        PokerSectionHeader(
                            title: "Active Members",
                            systemImage: "person.2.fill",
                            badgeText: "\(members.count)"
                        )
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
        .background((embedded ? PokerColors.deepBg : PokerColors.sheetBg).ignoresSafeArea())
    }

    private func pendingRequestRow(_ req: ClubMemberView) -> some View {
        PokerSurfaceCard(accentBorder: true, cornerRadius: 14, padding: 12) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(req.nickname)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PokerColors.textPrimary)
                        .lineLimit(1)
                    PokerStatusPill(text: "Pending Approval", tone: .gold, systemImage: "clock")
                }
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    Button {
                        approveRequest(req)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                            Text("Approve")
                                .font(.system(size: 12, weight: .bold))
                                .lineLimit(1)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(PokerColors.emeraldAction, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(busyUserId != nil)

                    Button {
                        rejectRequest(req)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(PokerColors.errorTint)
                            .frame(width: 36, height: 36)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(PokerColors.crimsonFold.opacity(0.6), lineWidth: 1)
                            )
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(busyUserId != nil)
                    .accessibilityLabel("Reject request")
                }
            }
        }
    }

    private func activeMemberRow(_ member: ClubMemberView) -> some View {
        let isSelf = member.userId == session.userId
        let isTargetOwner = member.role.caseInsensitiveCompare("Owner") == .orderedSame
        let isTargetManager = member.role.caseInsensitiveCompare("Manager") == .orderedSame
        let canChangeRole = club.isOwner &&
            !isSelf &&
            !isTargetOwner
        let canRemove = !isSelf &&
            !isTargetOwner &&
            (club.isOwner || (club.isManager && !isTargetManager))
        let roleTone: PokerPillTone = isTargetOwner ? .gold : (isTargetManager ? .live : .neutral)

        return PokerSurfaceCard(accentBorder: isTargetOwner, cornerRadius: 14, padding: 12) {
            HStack(spacing: 8) {
                PokerAvatarBadge(
                    avatarId: member.avatarId,
                    displayName: member.nickname,
                    size: 36,
                    borderColor: isTargetOwner ? PokerColors.gold.opacity(0.75) : (isTargetManager ? PokerColors.signalGood.opacity(0.6) : PokerColors.borderSubtle),
                    borderWidth: 1
                )
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(member.nickname)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                        if isSelf {
                            PokerStatusPill(text: "You", tone: .gold)
                        }
                    }
                    PokerStatusPill(
                        text: member.role,
                        tone: roleTone,
                        systemImage: isTargetOwner ? "crown.fill" : nil
                    )
                }
                Spacer(minLength: 4)
                HStack(spacing: 0) {
                    if canChangeRole {
                        Button {
                            roleChangeTarget = member
                        } label: {
                            Text(isTargetManager ? "Revoke Mgr" : "Make Mgr")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(isTargetManager ? PokerColors.textMuted : PokerColors.goldBright)
                                .lineLimit(1)
                                .padding(.horizontal, 9)
                                .frame(minHeight: 32)
                                .background(isTargetManager ? PokerColors.surfaceElevated : PokerColors.gold.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(
                                            isTargetManager ? PokerColors.borderSubtle : PokerColors.borderGold,
                                            lineWidth: 1
                                        )
                                )
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(busyUserId != nil)
                    }
                    if canRemove {
                        Button {
                            removeTarget = member
                        } label: {
                            Image(systemName: "person.fill.xmark")
                                .font(.system(size: 15))
                                .foregroundColor(PokerColors.crimsonFold)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(busyUserId != nil)
                        .accessibilityLabel("Remove member")
                    }
                }
            }
        }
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
            errorMessage = err.userFriendlyMessage(fallback: "Failed to load members")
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
                errorMessage = err.userFriendlyMessage(fallback: "Action failed")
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
                errorMessage = err.userFriendlyMessage(fallback: "Action failed")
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
                errorMessage = err.userFriendlyMessage(fallback: "Action failed")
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
                errorMessage = err.userFriendlyMessage(fallback: "Action failed")
            }
        }
    }
}

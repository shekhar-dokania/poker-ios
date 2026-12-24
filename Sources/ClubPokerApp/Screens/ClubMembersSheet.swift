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
    @State private var nicknameEditTarget: ClubNicknameEditTarget?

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
                    .background(PokerColors.surfaceDark)

                    membersContent
                }
                .background(PokerColors.surfaceDark.ignoresSafeArea())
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
            .sheet(item: $nicknameEditTarget) { target in
                EditClubNicknameSheetView(
                    api: api,
                    session: session,
                    club: club,
                    target: target.member,
                    onSaved: { updatedNick in
                        nicknameEditTarget = nil
                        if target.member.userId == session.userId {
                            onOwnNicknameChanged(updatedNick)
                        }
                        Task { await loadRosterAsync() }
                    },
                    onDismiss: { nicknameEditTarget = nil }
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

                        let selfMember = members.first(where: { $0.userId == session.userId })
                            ?? ClubMemberView(
                                userId: session.userId,
                                nickname: club.nickname.isEmpty ? (session.displayName.isEmpty ? "Player" : session.displayName) : club.nickname,
                                role: club.role,
                                status: club.status,
                                avatarId: session.avatarId,
                                nicknameLocked: false
                            )
                        selfNicknameCard(selfMember)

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

    private func selfNicknameCard(_ selfMember: ClubMemberView) -> some View {
        let locked = selfMember.nicknameLocked && !club.isOwner && !club.isManager
        return HStack(spacing: 10) {
            PokerAvatarBadge(
                avatarId: selfMember.avatarId ?? session.avatarId,
                displayName: selfMember.nickname,
                size: 38,
                borderColor: PokerColors.gold,
                borderWidth: 1.5
            )
            VStack(alignment: .leading, spacing: 2) {
                Text("Your Club Nickname")
                    .font(.system(size: 11))
                    .foregroundColor(PokerColors.textMuted)
                Text(selfMember.nickname)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(PokerColors.textPrimary)
                Text(locked ? "Locked by club admin" : "Shown at tables & leaderboards in \(club.name)")
                    .font(.system(size: 10))
                    .foregroundColor(locked ? PokerColors.textMuted : PokerColors.gold.opacity(0.85))
                    .lineLimit(1)
            }
            Spacer()
            if locked {
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10))
                    Text("Locked")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(PokerColors.textMuted)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(PokerColors.surfaceDark, in: RoundedRectangle(cornerRadius: 8))
            } else {
                Button {
                    nicknameEditTarget = ClubNicknameEditTarget(member: selfMember)
                } label: {
                    Text("Edit")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(PokerColors.goldSoft, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(PokerColors.gold.opacity(0.65), lineWidth: 1)
                        )
                }
                .disabled(busyUserId != nil)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
        )
    }

    private func activeMemberRow(_ member: ClubMemberView) -> some View {
        let isSelf = member.userId == session.userId
        let isTargetOwner = member.role.caseInsensitiveCompare("Owner") == .orderedSame
        let isTargetManager = member.role.caseInsensitiveCompare("Manager") == .orderedSame
        let canEditNickname = (isSelf && (!member.nicknameLocked || club.isOwner || club.isManager)) ||
            (!isSelf && !isTargetOwner && (club.isOwner || (club.isManager && !isTargetManager)))
        let canChangeRole = club.isOwner &&
            !isSelf &&
            !isTargetOwner
        let canRemove = !isSelf &&
            !isTargetOwner &&
            (club.isOwner || (club.isManager && !isTargetManager))

        return HStack(spacing: 8) {
            PokerAvatarBadge(
                avatarId: member.avatarId,
                displayName: member.nickname,
                size: 34
            )
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(member.nickname)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PokerColors.textPrimary)
                    if isSelf {
                        Text("You")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(PokerColors.gold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(PokerColors.gold.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))
                    }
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
            if canEditNickname {
                Button {
                    nicknameEditTarget = ClubNicknameEditTarget(member: member)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 32, height: 32)
                }
                .disabled(busyUserId != nil)
                .accessibilityLabel("Edit club nickname")
            }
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

private struct ClubNicknameEditTarget: Identifiable {
    let member: ClubMemberView
    var id: Int64 { member.userId }
}

private struct EditClubNicknameSheetView: View {
    let api: PokerApiClient
    let session: UserSession
    let club: ClubSummary
    let target: ClubMemberView
    let onSaved: (String) -> Void
    let onDismiss: () -> Void

    @State private var input: String
    @State private var saving: Bool = false
    @State private var errorMessage: String?
    @State private var suggestions: [String] = []

    init(
        api: PokerApiClient,
        session: UserSession,
        club: ClubSummary,
        target: ClubMemberView,
        onSaved: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.api = api
        self.session = session
        self.club = club
        self.target = target
        self.onSaved = onSaved
        self.onDismiss = onDismiss
        _input = State(initialValue: String(target.nickname.prefix(24)))
    }

    var body: some View {
        let isSelf = target.userId == session.userId
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let isValid = trimmed.count >= 2 && trimmed.count <= 24

        return VStack(spacing: 0) {
            SheetHeaderBar(
                title: isSelf ? "Edit Club Nickname" : "Rename \(target.nickname)",
                doneDisabled: saving,
                onDismiss: { if !saving { onDismiss() } }
            )
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Shown at tables & leaderboards in \(club.name).")
                        .font(.system(size: 13))
                        .foregroundColor(PokerColors.textMuted)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Club Nickname")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        TextField("Enter club nickname", text: $input)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled(true)
                            .disabled(saving)
                            .onChange(of: input) { _, newValue in
                                if newValue.count > 24 {
                                    input = String(newValue.prefix(24))
                                }
                                errorMessage = nil
                                suggestions = []
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 10))
                            .foregroundColor(PokerColors.textPrimary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(
                                        isValid ? PokerColors.gold.opacity(0.45) : PokerColors.crimsonFold,
                                        lineWidth: 1
                                    )
                            )
                        Text(isValid ? "\(trimmed.count)/24 • Unique in \(club.name)" : "Enter 2 to 24 characters")
                            .font(.system(size: 11))
                            .foregroundColor(isValid ? PokerColors.textMuted : PokerColors.errorTint)
                    }

                    if isSelf,
                       !session.displayName.isEmpty,
                       session.displayName.caseInsensitiveCompare(trimmed) != .orderedSame {
                        Button {
                            input = String(session.displayName.prefix(24))
                            errorMessage = nil
                            suggestions = []
                        } label: {
                            Text("Use global name (\(session.displayName))")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(PokerColors.gold)
                        }
                        .disabled(saving)
                    }

                    if !suggestions.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Text("Try:")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(PokerColors.textMuted)
                                ForEach(Array(suggestions.prefix(3)), id: \.self) { suggestion in
                                    Button {
                                        input = String(suggestion.prefix(24))
                                        errorMessage = nil
                                    } label: {
                                        Text(suggestion)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(PokerColors.gold)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(PokerColors.gold.opacity(0.14), in: Capsule())
                                            .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.5), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(saving)
                                }
                            }
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 12.5))
                            .foregroundColor(PokerColors.errorTint)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PokerColors.crimsonFold.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
                    }

                    HStack(spacing: 10) {
                        Button {
                            if !saving { onDismiss() }
                        } label: {
                            Text("Cancel")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .disabled(saving)

                        Button {
                            Task {
                                saving = true
                                errorMessage = nil
                                let res = await api.updateClubNickname(
                                    serverUrl: session.serverUrl,
                                    token: session.accessToken,
                                    clubId: club.clubId,
                                    targetUserId: target.userId,
                                    nickname: trimmed
                                )
                                saving = false
                                switch res {
                                case let .success(saved):
                                    onSaved(saved.nickname)
                                case let .failure(err):
                                    errorMessage = err.userFriendlyMessage(fallback: "Failed to update club nickname")
                                    if let apiErr = err as? PokerApiError, !apiErr.suggestions.isEmpty {
                                        suggestions = apiErr.suggestions
                                    }
                                }
                            }
                        } label: {
                            if saving {
                                ProgressView()
                                    .tint(PokerColors.onGold)
                            } else {
                                Text("Save")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(PokerColors.onGold)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 12))
                        .disabled(saving || !isValid)
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
        .background(PokerColors.surfaceDark.ignoresSafeArea())
        .presentationDetents([.medium])
        .interactiveDismissDisabled(saving)
    }
}

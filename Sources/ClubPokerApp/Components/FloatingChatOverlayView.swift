import ClubPokerCore
import SwiftUI

/// Floating bottom-edge thumb-zone chat entry point:
/// - Tap opens the compact one-handed chat drawer.
/// - Long-press or swipe up toggles the zero-modal quick-reaction bar.
/// - Horizontal drag past center snaps between bottom-right and bottom-left.
/// - Displays unread badge and auto-fading incoming text preview pill (unless muted).
struct FloatingChatOverlayView: View {
    let bottomPadding: CGFloat
    let onLeft: Bool
    let unreadCount: Int
    let chatMuted: Bool
    let previewMessage: ChatMessageUi?
    let chatOpen: Bool
    let hapticsEnabled: Bool
    let onSnapSide: (Bool) -> Void
    let onOpenChat: () -> Void
    let onDismissPreview: () -> Void
    let onSendReaction: (PresetReaction) -> Void
    var showQuickGreet: Bool = false
    var onSendQuickGreet: (() -> Void)? = nil

    @State private var quickReactExpanded = false
    @State private var dragOffsetX: CGFloat = 0
    @State private var swipeUpTriggered = false

    private let fabSize: CGFloat = 46
    private let edgePadding: CGFloat = 12
    private let swipeUpThreshold: CGFloat = 28

    var body: some View {
        GeometryReader { geo in
            let maxTravel = max(120, geo.size.width - fabSize - edgePadding * 2)
            let snapThreshold = max(80, maxTravel * 0.45)

            ZStack(alignment: onLeft ? .bottomLeading : .bottomTrailing) {
                // Tap-outside backdrop ONLY when quick-reaction bar is open so felt touches pass through at rest.
                if quickReactExpanded {
                    Color.black.opacity(0.001)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.14)) {
                                quickReactExpanded = false
                            }
                        }
                }

                VStack(alignment: onLeft ? .leading : .trailing, spacing: 8) {
                    if quickReactExpanded {
                        QuickReactionBarView(
                            maxWidth: max(200, geo.size.width - edgePadding * 2),
                            hapticsEnabled: hapticsEnabled,
                            onSelect: { reaction in
                                onSendReaction(reaction)
                                withAnimation(.easeOut(duration: 0.14)) {
                                    quickReactExpanded = false
                                }
                            }
                        )
                        .transition(.scale(scale: 0.9, anchor: onLeft ? .bottomLeading : .bottomTrailing).combined(with: .opacity))
                    }

                    HStack(alignment: .center, spacing: 8) {
                        let showPreview = previewMessage != nil && !chatMuted && !chatOpen && !quickReactExpanded
                        let maxPreviewW = max(120, geo.size.width - fabSize - edgePadding * 2 - 12)

                        if !onLeft, showQuickGreet, !showPreview, !chatOpen, !quickReactExpanded, let onSendQuickGreet {
                            Button(action: onSendQuickGreet) {
                                Text("Say Hi 👋")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(Color(argb: 0xDC0C1814), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 0.75))
                            }
                            .buttonStyle(.plain)
                            .transition(.scale(scale: 0.92, anchor: .trailing).combined(with: .opacity))
                        }

                        if !onLeft, showPreview, let previewMessage {
                            ChatPreviewPillView(
                                message: previewMessage,
                                maxWidth: min(220, maxPreviewW),
                                onTap: {
                                    onDismissPreview()
                                    onOpenChat()
                                },
                                onDismiss: onDismissPreview
                            )
                            .transition(.scale(scale: 0.92, anchor: .trailing).combined(with: .opacity))
                        }

                        fabButton(maxTravel: maxTravel, snapThreshold: snapThreshold)

                        if onLeft, showQuickGreet, !showPreview, !chatOpen, !quickReactExpanded, let onSendQuickGreet {
                            Button(action: onSendQuickGreet) {
                                Text("Say Hi 👋")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(Color(argb: 0xDC0C1814), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 0.75))
                            }
                            .buttonStyle(.plain)
                            .transition(.scale(scale: 0.92, anchor: .leading).combined(with: .opacity))
                        }

                        if onLeft, showPreview, let previewMessage {
                            ChatPreviewPillView(
                                message: previewMessage,
                                maxWidth: min(220, maxPreviewW),
                                onTap: {
                                    onDismissPreview()
                                    onOpenChat()
                                },
                                onDismiss: onDismissPreview
                            )
                            .transition(.scale(scale: 0.92, anchor: .leading).combined(with: .opacity))
                        }
                    }
                }
                .padding(.horizontal, edgePadding)
                .padding(.bottom, bottomPadding)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: onLeft ? .bottomLeading : .bottomTrailing)
        }
        .onChange(of: chatOpen) { _, open in
            if open {
                quickReactExpanded = false
            }
        }
        .animation(.easeOut(duration: 0.16), value: quickReactExpanded)
        .animation(.easeOut(duration: 0.18), value: previewMessage?.id)
    }

    private func fabButton(maxTravel: CGFloat, snapThreshold: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            Circle()
                .fill(PokerColors.sheetBg.opacity(0.92))
                .frame(width: fabSize, height: fabSize)
                .overlay(
                    Circle().strokeBorder(
                        quickReactExpanded ? Color.white : PokerColors.borderGold,
                        lineWidth: 1.5
                    )
                )
                .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
                .overlay(
                    Image(systemName: chatMuted ? "bell.slash.fill" : "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(chatMuted ? PokerColors.textMuted : PokerColors.gold)
                )

            if unreadCount > 0 && !chatMuted {
                let badgeLabel = unreadCount > 9 ? "9+" : "\(unreadCount)"
                Text(badgeLabel)
                    .font(.system(size: 10, weight: .heavy).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(PokerColors.crimsonFold, in: Capsule())
                    .overlay(Capsule().strokeBorder(PokerColors.gold, lineWidth: 1))
                    .offset(x: 3, y: -3)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .offset(x: dragOffsetX)
        .contentShape(Circle())
        .onTapGesture {
            if quickReactExpanded {
                withAnimation(.easeOut(duration: 0.14)) {
                    quickReactExpanded = false
                }
            } else {
                onOpenChat()
            }
        }
        .onLongPressGesture(minimumDuration: 0.42) {
            PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                quickReactExpanded.toggle()
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if !swipeUpTriggered && dy < -swipeUpThreshold && abs(dy) > abs(dx) * 1.25 {
                        swipeUpTriggered = true
                        dragOffsetX = 0
                        PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                            quickReactExpanded = true
                        }
                        return
                    }
                    guard !swipeUpTriggered else { return }
                    if quickReactExpanded && abs(dx) > 12 {
                        quickReactExpanded = false
                    }
                    if onLeft {
                        dragOffsetX = min(maxTravel, max(-20, dx))
                    } else {
                        dragOffsetX = max(-maxTravel, min(20, dx))
                    }
                }
                .onEnded { value in
                    defer {
                        swipeUpTriggered = false
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                            dragOffsetX = 0
                        }
                    }
                    guard !swipeUpTriggered else { return }
                    let dx = value.translation.width
                    let movedRightToLeft = !onLeft && dx < -snapThreshold
                    let movedLeftToRight = onLeft && dx > snapThreshold
                    if movedRightToLeft || movedLeftToRight {
                        PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                        onSnapSide(!onLeft)
                    }
                }
        )
        .accessibilityLabel("Table Chat")
    }
}

private struct QuickReactionBarView: View {
    let maxWidth: CGFloat
    let hapticsEnabled: Bool
    let onSelect: (PresetReaction) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(PresetReaction.allCases.filter { !$0.isAnimatedSticker }) { reaction in
                    Button {
                        PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                        onSelect(reaction)
                    } label: {
                        Text(reaction.label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(PokerColors.surfaceElevated, in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.borderGold, lineWidth: 1))
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .frame(maxWidth: min(328, maxWidth))
        .background(PokerColors.sheetBg.opacity(0.95), in: Capsule())
        .overlay(Capsule().strokeBorder(PokerColors.borderGold, lineWidth: 1.2))
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
    }
}

func isEmojiOnlyText(_ raw: String) -> Bool {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.count <= 3 else { return false }
    return trimmed.unicodeScalars.allSatisfy { scalar in
        scalar.properties.isEmojiPresentation
            || scalar.value == 0xFE0F
            || scalar.value == 0x200D
            || (scalar.properties.isEmoji && scalar.value > 0x238C)
    }
}

private struct ChatPreviewPillView: View {
    let message: ChatMessageUi
    let maxWidth: CGFloat
    let onTap: () -> Void
    let onDismiss: () -> Void

    @State private var swipeX: CGFloat = 0

    var body: some View {
        let isEmoji = isEmojiOnlyText(message.text)
        let isSticker = PresetReaction.fromLabel(message.text)?.isAnimatedSticker == true

        Button(action: onTap) {
            if isEmoji || isSticker {
                HStack(spacing: 6) {
                    Text(message.senderName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PokerColors.gold)
                    Text(message.text)
                        .font(.system(size: isEmoji ? 18 : 12, weight: .bold))
                        .foregroundStyle(.white)
                }
                .lineLimit(1)
                .shadow(color: .black.opacity(0.75), radius: 5, y: 2)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
            } else {
                HStack(spacing: 6) {
                    Circle()
                        .fill(PokerColors.gold)
                        .frame(width: 6, height: 6)
                    (
                        Text("\(message.senderName): ")
                            .fontWeight(.semibold)
                            .foregroundColor(PokerColors.gold) +
                        Text(message.text)
                            .foregroundColor(.white.opacity(0.95))
                    )
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(
                    PokerColors.sheetBg.opacity(0.90),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: maxWidth, alignment: .trailing)
        .offset(x: swipeX)
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    swipeX = value.translation.width
                }
                .onEnded { value in
                    if abs(value.translation.width) > 40 {
                        onDismiss()
                    }
                    swipeX = 0
                }
        )
    }
}

/// Compact thumb-first table chat drawer (~48% screen height) keeping the live felt visible above.
struct OneHandedChatSheetView: View {
    let messages: [ChatMessageUi]
    let heroUserId: Int64
    let isHeroTurn: Bool
    let chatMuted: Bool
    let hapticsEnabled: Bool
    let blockedCount: Int
    let onToggleMute: (Bool) -> Void
    let onDismiss: () -> Void
    let onSendText: (String) -> Void
    let onSendReaction: (PresetReaction) -> Void
    let onReportMessage: (ChatMessageUi) async -> Result<Int64, Error>
    let onBlockUser: (Int64) async -> Result<Void, Error>
    let onUnblockAll: () async -> Void
    var isFloating: Bool = false
    var canFloat: Bool = false
    var onToggleFloating: (() -> Void)? = nil
    var onDragChanged: ((CGSize) -> Void)? = nil
    var onDragEnded: ((CGSize) -> Void)? = nil
    var contextualPhrases: [String] = ChatQuickReplies.banterPhrases
    var recentEmojis: [String] = []
    var onRecordEmoji: (String) -> Void = { _ in }

    @State private var draft = ""
    @State private var turnPulse = false
    @State private var moderationFeedback: String? = nil
    @State private var pickerOpen = false

    private var headerDragGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                onDragChanged?(value.translation)
            }
            .onEnded { value in
                onDragEnded?(value.translation)
            }
    }

    var body: some View {
        VStack(spacing: 8) {
            if isFloating {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 40, height: 4)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .gesture(headerDragGesture)
                    .accessibilityHidden(true)
            }

            // Header: Draggable title/spacer + "Your turn • Tap to act" guard + Pin/Float + Mute + Close
            HStack(spacing: 4) {
                HStack(spacing: 8) {
                    Text("Table Chat")
                        .font(PokerTypography.titleMedium)
                        .fontWeight(.bold)
                        .foregroundStyle(PokerColors.textPrimary)

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
                .gesture(isFloating ? headerDragGesture : nil)

                if isHeroTurn {
                    Button(action: onDismiss) {
                        Text("Your turn • Tap to act")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.gold, in: Capsule())
                    }
                    .opacity(turnPulse ? 1.0 : 0.65)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true)) {
                            turnPulse = true
                        }
                    }
                    .onDisappear {
                        turnPulse = false
                    }
                }

                if canFloat, let onToggleFloating {
                    Button(action: onToggleFloating) {
                        Image(systemName: isFloating ? "pin.slash.fill" : "pin.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(isFloating ? PokerColors.gold : PokerColors.textMuted)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isFloating ? "Dock Chat to Side" : "Float Chat Panel")
                }

                Button {
                    onToggleMute(!chatMuted)
                } label: {
                    Image(systemName: chatMuted ? "bell.slash.fill" : "bell.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(chatMuted ? PokerColors.crimsonFold : PokerColors.gold)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(chatMuted ? "Unmute Chat" : "Mute Chat")

                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(PokerColors.textMuted)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Chat")
            }

            PokerHairlineDivider()

            if blockedCount > 0 || moderationFeedback != nil {
                HStack(spacing: 8) {
                    if let feedback = moderationFeedback {
                        Text(feedback)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.signalGood)
                            .lineLimit(1)
                    }
                    Spacer()
                    if blockedCount > 0 {
                        Button {
                            Task {
                                await onUnblockAll()
                                moderationFeedback = "Unblocked all players."
                            }
                        } label: {
                            Text("\(blockedCount) blocked • Unblock")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(PokerColors.gold)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(PokerColors.goldSoft, in: Capsule())
                        }
                    }
                }
            }

            // Middle: Grouped bubble message feed (auto-scrolls to newest)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if messages.isEmpty {
                            Text("No messages yet. Say hi to the table!")
                                .font(.system(size: 13))
                                .foregroundStyle(PokerColors.textMuted)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, 36)
                        } else {
                            ForEach(Array(messages.enumerated()), id: \.element.id) { idx, msg in
                                let isHero = heroUserId != 0 && msg.senderUserId == heroUserId
                                let prev = idx > 0 ? messages[idx - 1] : nil
                                let handChanged = msg.handId > 0 && (prev == nil || prev?.handId != msg.handId)
                                let streetChanged = !handChanged
                                    && msg.handId > 0
                                    && !msg.streetLabel.isEmpty
                                    && prev?.handId == msg.handId
                                    && prev?.streetLabel != msg.streetLabel
                                let dividerLabel: String? = {
                                    if handChanged {
                                        return msg.streetLabel.isEmpty
                                            ? "Hand #\(msg.handId)"
                                            : "Hand #\(msg.handId) • \(msg.streetLabel)"
                                    }
                                    if streetChanged {
                                        return msg.streetLabel
                                    }
                                    return nil
                                }()
                                let isSameGroup = dividerLabel == nil
                                    && prev != nil
                                    && prev?.senderUserId == msg.senderUserId
                                    && (msg.timestampMs <= 0 || (prev?.timestampMs ?? 0) <= 0 || (msg.timestampMs - (prev?.timestampMs ?? 0)) <= 120_000)

                                if let dividerLabel {
                                    HStack(spacing: 8) {
                                        PokerHairlineDivider()
                                        Text(dividerLabel)
                                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(PokerColors.textMuted.opacity(0.85))
                                            .fixedSize()
                                        PokerHairlineDivider()
                                    }
                                    .padding(.vertical, 6)
                                    .padding(.top, idx == 0 ? 0 : 4)
                                }

                                ChatBubbleRowView(
                                    message: msg,
                                    isHero: isHero,
                                    showHeader: !isSameGroup,
                                    onReport: {
                                        Task {
                                            let res = await onReportMessage(msg)
                                            if case .success = res {
                                                moderationFeedback = "Reported \(msg.senderName). Thank you."
                                            }
                                        }
                                    },
                                    onBlock: {
                                        Task {
                                            let res = await onBlockUser(msg.senderUserId)
                                            if case .success = res {
                                                moderationFeedback = "Blocked \(msg.senderName)."
                                            }
                                        }
                                    }
                                )
                                .padding(.top, idx == 0 || dividerLabel != nil ? 0 : (isSameGroup ? 3 : 10))
                                .id(msg.id)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: .infinity)
                .onAppear {
                    if let lastId = messages.last?.id {
                        proxy.scrollTo(lastId, anchor: .bottom)
                    }
                }
                .onChange(of: messages.last?.id) { _, lastId in
                    guard let lastId else { return }
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(lastId, anchor: .bottom)
                    }
                }
            }

            // Thumb-zone Quick-Send Selectors: Friendly recent-first emojis + context-aware text replies
            let emojiRow: [String] = {
                var seen = Set<String>()
                var out: [String] = []
                for e in recentEmojis + ChatQuickReplies.friendlyEmojis {
                    if seen.insert(e).inserted { out.append(e) }
                }
                return out
            }()
            VStack(alignment: .leading, spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(emojiRow, id: \.self) { emoji in
                            QuickChatChipView(label: emoji, isAccent: true) {
                                PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                                onRecordEmoji(emoji)
                                if let preset = PresetReaction.fromLabel(emoji) {
                                    onSendReaction(preset)
                                } else {
                                    onSendText(emoji)
                                }
                            }
                        }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(contextualPhrases, id: \.self) { phrase in
                            QuickChatChipView(label: phrase, isAccent: false) {
                                PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                                onSendText(phrase)
                            }
                        }
                    }
                }
            }

            if pickerOpen {
                PokerStickerGridTrayView(
                    hapticsEnabled: hapticsEnabled,
                    onSendReaction: { reaction in
                        onSendReaction(reaction)
                        withAnimation(.easeOut(duration: 0.14)) {
                            pickerOpen = false
                        }
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            PokerHairlineDivider()

            // Bottom Compose Bar (right-thumb layout: text field -> stickers/reactions -> send)
            HStack(spacing: 8) {
                TextField("Message table...", text: $draft)
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .pokerTextFieldChrome()
                    .submitLabel(.send)
                    .onChange(of: draft) { _, newVal in
                        if newVal.count > 120 { draft = String(newVal.prefix(120)) }
                    }
                    .onSubmit {
                        sendDraft()
                    }

                Button {
                    PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                    withAnimation(.easeOut(duration: 0.18)) {
                        pickerOpen.toggle()
                    }
                } label: {
                    Image(systemName: pickerOpen ? "keyboard" : "face.smiling.inverse")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(pickerOpen ? PokerColors.onGold : PokerColors.gold)
                        .frame(width: 38, height: 38)
                        .background(pickerOpen ? PokerColors.gold : PokerColors.surfaceElevated, in: Circle())
                        .overlay(Circle().strokeBorder(PokerColors.borderGold, lineWidth: 1))
                }
                .accessibilityLabel("Stickers and trolling reactions")

                let canSend = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button(action: sendDraft) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(canSend ? PokerColors.onGold : PokerColors.textMuted)
                        .frame(width: 40, height: 40)
                        .background(canSend ? PokerColors.gold : PokerColors.surfaceElevated, in: Circle())
                }
                .disabled(!canSend)
            }
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(PokerColors.sheetBg)
    }

    private func sendDraft() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
        onSendText(trimmed)
        draft = ""
    }
}

/// Non-blocking, freely draggable & resizable floating chat container for iPad regular width.
/// Exposes drag callbacks so only the chat grip pill and title/spacer area drag, keeping header buttons 100% tappable.
struct FloatingChatPanelView<Content: View>: View {
    let initialNormX: Float
    let initialNormY: Float
    let initialWidth: Float
    let initialHeight: Float
    let onPositionChanged: (Float, Float) -> Void
    let onSizeChanged: (Float, Float) -> Void
    @ViewBuilder let content: (_ onDragChanged: @escaping (CGSize) -> Void, _ onDragEnded: @escaping (CGSize) -> Void) -> Content

    @State private var dragTranslation: CGSize = .zero
    @State private var resizeTranslation: CGSize = .zero
    @State private var normX: Float
    @State private var normY: Float
    @State private var storedWidth: CGFloat
    @State private var storedHeight: CGFloat

    private let edgePadding: CGFloat = 12
    private let topEdgePadding: CGFloat = 62
    private let minPanelWidth: CGFloat = 260
    private let minPanelHeight: CGFloat = 260

    init(
        initialNormX: Float,
        initialNormY: Float,
        initialWidth: Float,
        initialHeight: Float,
        onPositionChanged: @escaping (Float, Float) -> Void,
        onSizeChanged: @escaping (Float, Float) -> Void,
        @ViewBuilder content: @escaping (_ onDragChanged: @escaping (CGSize) -> Void, _ onDragEnded: @escaping (CGSize) -> Void) -> Content
    ) {
        self.initialNormX = initialNormX
        self.initialNormY = initialNormY
        self.initialWidth = initialWidth
        self.initialHeight = initialHeight
        self.onPositionChanged = onPositionChanged
        self.onSizeChanged = onSizeChanged
        self.content = content
        _normX = State(initialValue: min(1, max(0, initialNormX)))
        _normY = State(initialValue: min(1, max(0, initialNormY)))
        _storedWidth = State(initialValue: CGFloat(max(0, initialWidth)))
        _storedHeight = State(initialValue: CGFloat(max(0, initialHeight)))
    }

    var body: some View {
        GeometryReader { geo in
            let maxPanelWidth = min(560, max(minPanelWidth, geo.size.width - edgePadding * 2))
            let maxPanelHeight = min(720, max(minPanelHeight, geo.size.height - topEdgePadding - edgePadding))

            let defaultWidth = min(300, max(260, geo.size.width * 0.28))
            let defaultHeight = min(380, max(280, geo.size.height * 0.44))
            let baseWidth = min(maxPanelWidth, max(minPanelWidth, storedWidth > 0 ? storedWidth : defaultWidth))
            let baseHeight = min(maxPanelHeight, max(minPanelHeight, storedHeight > 0 ? storedHeight : defaultHeight))

            let effectiveWidth = min(maxPanelWidth, max(minPanelWidth, baseWidth + resizeTranslation.width))
            let effectiveHeight = min(maxPanelHeight, max(minPanelHeight, baseHeight + resizeTranslation.height))

            let baseMinCenterX = edgePadding + baseWidth / 2
            let baseMaxCenterX = max(baseMinCenterX, geo.size.width - edgePadding - baseWidth / 2)
            let baseMinCenterY = topEdgePadding + baseHeight / 2
            let baseMaxCenterY = max(baseMinCenterY, geo.size.height - edgePadding - baseHeight / 2)
            let baseSpanX = max(0, baseMaxCenterX - baseMinCenterX)
            let baseSpanY = max(0, baseMaxCenterY - baseMinCenterY)

            let baseCenterX = baseMinCenterX + CGFloat(normX) * baseSpanX
            let baseCenterY = baseMinCenterY + CGFloat(normY) * baseSpanY

            // Keep top-left corner anchored while resizing from the bottom-right handle.
            let anchorTopLeftX = baseCenterX - baseWidth / 2
            let anchorTopLeftY = baseCenterY - baseHeight / 2

            let minCenterX = edgePadding + effectiveWidth / 2
            let maxCenterX = max(minCenterX, geo.size.width - edgePadding - effectiveWidth / 2)
            let minCenterY = topEdgePadding + effectiveHeight / 2
            let maxCenterY = max(minCenterY, geo.size.height - edgePadding - effectiveHeight / 2)

            let rawCenterX = (resizeTranslation != .zero ? anchorTopLeftX + effectiveWidth / 2 : baseCenterX) + dragTranslation.width
            let rawCenterY = (resizeTranslation != .zero ? anchorTopLeftY + effectiveHeight / 2 : baseCenterY) + dragTranslation.height
            let clampedX = min(maxCenterX, max(minCenterX, rawCenterX))
            let clampedY = min(maxCenterY, max(minCenterY, rawCenterY))

            content(
                { translation in
                    dragTranslation = translation
                },
                { translation in
                    let finalX = min(maxCenterX, max(minCenterX, baseCenterX + translation.width))
                    let finalY = min(maxCenterY, max(minCenterY, baseCenterY + translation.height))
                    let nextNormX = baseSpanX > 0 ? Float((finalX - baseMinCenterX) / baseSpanX) : 0.5
                    let nextNormY = baseSpanY > 0 ? Float((finalY - baseMinCenterY) / baseSpanY) : 0.5
                    normX = min(1, max(0, nextNormX))
                    normY = min(1, max(0, nextNormY))
                    dragTranslation = .zero
                    onPositionChanged(normX, normY)
                }
            )
            .frame(width: effectiveWidth, height: effectiveHeight)
            .background(PokerColors.sheetBg)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(PokerColors.borderGold, lineWidth: 1)
            )
            .overlay(alignment: .bottomTrailing) {
                // Subtle corner resize grip (drag bottom-right corner to resize).
                ResizeGripHandleView()
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { value in
                                resizeTranslation = value.translation
                            }
                            .onEnded { value in
                                let finalW = min(maxPanelWidth, max(minPanelWidth, baseWidth + value.translation.width))
                                let finalH = min(maxPanelHeight, max(minPanelHeight, baseHeight + value.translation.height))
                                let newMinCX = edgePadding + finalW / 2
                                let newMaxCX = max(newMinCX, geo.size.width - edgePadding - finalW / 2)
                                let newMinCY = topEdgePadding + finalH / 2
                                let newMaxCY = max(newMinCY, geo.size.height - edgePadding - finalH / 2)
                                let newSpanX = max(0, newMaxCX - newMinCX)
                                let newSpanY = max(0, newMaxCY - newMinCY)
                                let finalCX = min(newMaxCX, max(newMinCX, anchorTopLeftX + finalW / 2))
                                let finalCY = min(newMaxCY, max(newMinCY, anchorTopLeftY + finalH / 2))
                                normX = min(1, max(0, newSpanX > 0 ? Float((finalCX - newMinCX) / newSpanX) : 0.5))
                                normY = min(1, max(0, newSpanY > 0 ? Float((finalCY - newMinCY) / newSpanY) : 0.5))
                                storedWidth = finalW
                                storedHeight = finalH
                                resizeTranslation = .zero
                                onSizeChanged(Float(finalW), Float(finalH))
                                onPositionChanged(normX, normY)
                            }
                    )
                    .accessibilityLabel("Resize Chat Panel")
            }
            .shadow(color: .black.opacity(0.5), radius: 18, x: 0, y: 8)
            .position(x: clampedX, y: clampedY)
        }
        .ignoresSafeArea(.container, edges: [])
    }
}

private struct ResizeGripHandleView: View {
    var body: some View {
        Canvas { context, size in
            let stroke = StrokeStyle(lineWidth: 1.5, lineCap: .round)
            let color = PokerColors.gold.opacity(0.6)
            for offset in [4.0, 9.0] {
                var path = Path()
                path.move(to: CGPoint(x: size.width - offset - 7, y: size.height - 4))
                path.addLine(to: CGPoint(x: size.width - 4, y: size.height - offset - 7))
                context.stroke(path, with: .color(color), style: stroke)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct QuickChatChipView: View {
    let label: String
    let isAccent: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isAccent ? PokerColors.gold : PokerColors.textPrimary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    isAccent ? PokerColors.surfaceElevated : PokerColors.cardGradientBottom,
                    in: Capsule()
                )
                .overlay(
                    Capsule().strokeBorder(
                        isAccent ? PokerColors.borderGold : PokerColors.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
    }
}

private struct ChatBubbleRowView: View {
    let message: ChatMessageUi
    let isHero: Bool
    var showHeader: Bool = true
    let onReport: () -> Void
    let onBlock: () -> Void

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    var body: some View {
        let timeText = message.timestampMs > 0
            ? Self.timeFormatter.string(from: Date(timeIntervalSince1970: Double(message.timestampMs) / 1000.0))
            : ""
        let sticker = PresetReaction.fromLabel(message.text).flatMap { $0.isAnimatedSticker ? $0 : nil }
        let isEmoji = sticker == nil && isEmojiOnlyText(message.text)

        VStack(alignment: isHero ? .trailing : .leading, spacing: 3) {
            if showHeader && (!isHero || !timeText.isEmpty) {
                HStack(spacing: 6) {
                    if !isHero {
                        Text(message.senderName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.gold.opacity(0.92))
                            .lineLimit(1)
                    }
                    if !timeText.isEmpty {
                        Text(timeText)
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(PokerColors.textMuted.opacity(0.8))
                    }
                    if !isHero && message.senderUserId > 0 {
                        Menu {
                            Button {
                                onReport()
                            } label: {
                                Label("Report Message", systemImage: "flag")
                            }
                            Button(role: .destructive) {
                                onBlock()
                            } label: {
                                Label("Block \(message.senderName)", systemImage: "hand.raised.slash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(PokerColors.textMuted)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                        }
                        .accessibilityLabel("Message options")
                    }
                }
                .padding(.horizontal, 4)
            }

            HStack(spacing: 0) {
                if isHero { Spacer(minLength: 40) }

                Group {
                    if let sticker {
                        AnimatedPokerStickerView(sticker: sticker, compact: false)
                            .padding(.vertical, 2)
                    } else if isEmoji {
                        Text(message.text)
                            .font(.system(size: 28))
                            .padding(.horizontal, 2)
                            .padding(.vertical, 1)
                    } else {
                        Text(message.text)
                            .font(.system(size: 13.5, weight: message.isReaction ? .semibold : .regular))
                            .foregroundStyle(message.isReaction ? PokerColors.gold : .white.opacity(0.95))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                isHero ? PokerColors.gold.opacity(0.16) : PokerColors.surfaceElevated.opacity(0.82),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(isHero ? PokerColors.borderGold : PokerColors.borderSubtle, lineWidth: 1)
                            )
                    }
                }
                .contextMenu {
                    if !isHero && message.senderUserId > 0 {
                        Button {
                            onReport()
                        } label: {
                            Label("Report Message", systemImage: "flag")
                        }
                        Button(role: .destructive) {
                            onBlock()
                        } label: {
                            Label("Block \(message.senderName)", systemImage: "hand.raised.slash")
                        }
                    }
                }

                if !isHero { Spacer(minLength: 40) }
            }
        }
        .frame(maxWidth: .infinity, alignment: isHero ? .trailing : .leading)
    }
}

private struct PokerStickerGridTrayView: View {
    let hapticsEnabled: Bool
    let onSendReaction: (PresetReaction) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        let stickers = PresetReaction.allCases.filter { $0.isAnimatedSticker }
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(stickers) { sticker in
                Button {
                    PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                    onSendReaction(sticker)
                } label: {
                    AnimatedPokerStickerView(sticker: sticker, compact: true)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 2)
                        .background(PokerColors.cardGradientBottom, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(PokerColors.borderGold.opacity(0.7), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
        )
    }
}

struct AnimatedPokerStickerView: View {
    let sticker: PresetReaction
    let compact: Bool
    @State private var animate = false

    var body: some View {
        let emojiSize: CGFloat = compact ? 20 : 28
        let titleSize: CGFloat = compact ? 8.5 : 11.5

        VStack(spacing: 3) {
            Text(sticker.label)
                .font(.system(size: emojiSize))
                .scaleEffect(animate ? 1.12 : 0.94)
                .rotationEffect(.degrees(rotationAngle))
                .offset(y: yOffset)
                .animation(.easeInOut(duration: animDuration).repeatForever(autoreverses: true), value: animate)

            if let title = sticker.stickerTitle {
                Text(title.uppercased())
                    .font(.system(size: titleSize, weight: .heavy))
                    .foregroundStyle(PokerColors.gold)
                    .tracking(0.4)
                    .lineLimit(1)
            }
        }
        .onAppear { animate = true }
    }

    private var rotationAngle: Double {
        switch sticker {
        case .stickerBluffBusted, .stickerTankClock, .stickerIceCold, .stickerRipStack: return animate ? 7 : -7
        case .stickerDonation: return animate ? -6 : 6
        default: return 0
        }
    }

    private var yOffset: CGFloat {
        switch sticker {
        case .stickerShipIt, .stickerRiverMagic, .stickerOneTime: return animate ? -4 : 2
        case .stickerHooked, .stickerDrama, .stickerDinnerTime, .stickerPrinter: return animate ? -3 : 1
        default: return 0
        }
    }

    private var animDuration: Double {
        switch sticker {
        case .stickerTankClock, .stickerIceCold: return 0.35
        case .stickerBluffBusted, .stickerRipStack: return 0.42
        default: return 0.65
        }
    }
}

struct SeatAnimatedStickerPillView: View {
    let sticker: PresetReaction
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 6) {
            Text(sticker.label)
                .font(.system(size: 22))
                .scaleEffect(pulse ? 1.18 : 0.94)
            if let title = sticker.stickerTitle {
                Text(title)
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color(argb: 0xE60B1612), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75))
        .fixedSize(horizontal: true, vertical: true)
        .shadow(color: .black.opacity(0.55), radius: pulse ? 8 : 4, y: 2)
        .animation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true), value: pulse)
        .onAppear { pulse = true }
    }
}

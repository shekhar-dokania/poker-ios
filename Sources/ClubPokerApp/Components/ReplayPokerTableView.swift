import ClubPokerCore
import SwiftUI

struct ReplayPokerTableView: View {
    let replay: HandReplayView
    let frame: ReplayFrame
    let heroUserId: Int64
    let fourColorDeck: Bool
    var displayInBigBlinds: Bool = false

    @State private var spotlightAngle: Double = 0
    @State private var spotlightVisible: Bool = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let maxSeatIdx = max(1, replay.participants.map(\.seat).max() ?? 1)
            let totalSlots = maxSeatIdx >= 6 ? 9 : (maxSeatIdx >= 2 ? 6 : 2)
            let heroSeatNum = replay.participants.first(where: { $0.userId == heroUserId })?.seat ?? 0
            let isDualReplay = !(replay.boardB?.isEmpty ?? true)
            let isCompactPreview = h < 270 || w < 340
            let geom = computeSeatRingGeometry(
                widthDp: Float(w),
                heightDp: Float(h),
                totalSeats: totalSlots,
                heroSeat: heroSeatNum,
                edgeMarginDp: isCompactPreview ? 6 : 12,
                bottomMarginDp: isCompactPreview ? 6 : (totalSlots >= 7 ? 18 : 16),
                isReplay: isCompactPreview
            )
            let tightFullArena = geom.compact || w < 375
            let cardW: CGFloat = isDualReplay
                ? (isCompactPreview ? 20 : (tightFullArena ? 26 : 31))
                : (isCompactPreview ? 24 : (tightFullArena ? 32 : 38))
            let cardH: CGFloat = isDualReplay
                ? (isCompactPreview ? 28 : (tightFullArena ? 37 : 44))
                : (isCompactPreview ? 34 : (tightFullArena ? 46 : 54))
            let cardCorner: CGFloat = cardW <= 26 ? 5 : 8
            let boardCardSpacing: CGFloat = isCompactPreview ? 2 : (isDualReplay && tightFullArena ? 3 : 4)
            let dealtCountA = frame.boardA.compactMap { $0 }.count
            let participantsBySeat = Dictionary(uniqueKeysWithValues: replay.participants.map { ($0.seat, $0) })
            let hasAnyWinner = frame.seats.values.contains { $0.wonAmount > 0 }
            let winCardsA: Set<Int> = hasAnyWinner ? Set(replay.winningCards) : []
            let winCardsB: Set<Int> = hasAnyWinner ? Set(replay.winningCardsB) : []
            let winCardsAll: Set<Int> = winCardsA.union(winCardsB)
            let blindSeats = computeReplayBlindSeats(replay)
            let effectiveBb = max(1, replay.bigBlind)
            let actingTarget: (hasActor: Bool, targetAngle: Double) = {
                guard !hasAnyWinner, let acting = frame.actingSeat else { return (false, 0) }
                let visualSlot = (acting - heroSeatNum + totalSlots * 4) % totalSlots
                guard let pos = geom.seats.first(where: { $0.visualSlot == visualSlot }) else { return (false, 0) }
                let angle = atan2(Double(pos.centerY - geom.cy), Double(pos.centerX - geom.cx))
                return (true, angle)
            }()

            ZStack(alignment: .topLeading) {
                // Stadium Felt Oval + Wood Rail + Gold Trim matching live TableScreen
                stadiumTableBackground(
                    width: w,
                    height: h,
                    compact: geom.compact,
                    isCompactPreview: isCompactPreview
                )

                // Rotating Gold Spotlight Cone pointing toward acting seat
                ReplaySpotlightBeamView(
                    angle: spotlightAngle,
                    intensity: spotlightVisible ? 1.0 : 0.0,
                    compact: geom.compact,
                    isCompactPreview: isCompactPreview
                )
                .frame(width: w, height: h)
                .allowsHitTesting(false)

                // Center Pot + Community Board + Winning-Combo Highlights + Rabbit Hunt Pill
                VStack(spacing: isCompactPreview ? 3 : (frame.hasBoardB ? 5 : 7)) {
                    if frame.potTotal > 0 || frame.boardA.contains(where: { $0 != nil }) {
                        Text("POT \(formatChipAmount(chips: frame.potTotal, bigBlind: effectiveBb, displayInBigBlinds: displayInBigBlinds))")
                            .font(.system(size: isCompactPreview ? 10 : (frame.hasBoardB ? 12.5 : 14), weight: .heavy).monospacedDigit())
                            .foregroundStyle(PokerColors.goldBright)
                            .lineLimit(1)
                            .padding(.horizontal, isCompactPreview ? 9 : 14)
                            .padding(.vertical, isCompactPreview ? 2.5 : 4.5)
                            .background(Color(hex: 0x05100D).opacity(0.80), in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.borderGold, lineWidth: 1.2))
                            .shadow(color: Color.black.opacity(0.35), radius: 4, y: 2)
                    }

                    HStack(spacing: boardCardSpacing) {
                        if frame.hasBoardB {
                            Text("R1")
                                .font(.system(size: isCompactPreview ? 8.5 : 9, weight: .heavy))
                                .foregroundStyle(PokerColors.goldBright)
                                .frame(width: isCompactPreview ? 14 : 15)
                        }
                        ForEach(0..<5, id: \.self) { i in
                            let card = i < frame.boardA.count ? frame.boardA[i] : nil
                            let rabbitIdx = i - dealtCountA
                            let rabbit = (card == nil && rabbitIdx >= 0 && rabbitIdx < frame.rabbitHunt.count)
                                ? frame.rabbitHunt[rabbitIdx]
                                : nil
                            if let card {
                                let inCombo = !winCardsA.isEmpty && winCardsA.contains(card.raw)
                                let comboDimmed = !winCardsA.isEmpty && !inCombo
                                PlayingCardView(
                                    card: card,
                                    width: cardW,
                                    height: cardH,
                                    dimmed: comboDimmed,
                                    fourColorDeck: fourColorDeck,
                                    isWinningHighlight: inCombo
                                )
                                .shadow(color: inCombo ? PokerColors.goldBright.opacity(0.50) : .clear, radius: inCombo ? 6 : 0)
                                .offset(y: inCombo ? -4 : 0)
                                .opacity(comboDimmed ? 0.45 : 1.0)
                            } else if let rabbit {
                                PlayingCardView(
                                    card: rabbit,
                                    width: cardW,
                                    height: cardH,
                                    dimmed: true,
                                    fourColorDeck: fourColorDeck
                                )
                            } else {
                                RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
                                    .frame(width: cardW, height: cardH)
                            }
                        }
                    }

                    if frame.hasBoardB {
                        HStack(spacing: boardCardSpacing) {
                            Text("R2")
                                .font(.system(size: isCompactPreview ? 8.5 : 9, weight: .heavy))
                                .foregroundStyle(PokerColors.goldBright)
                                .frame(width: isCompactPreview ? 14 : 15)
                            ForEach(0..<5, id: \.self) { i in
                                let card = i < frame.boardB.count ? frame.boardB[i] : nil
                                if let card {
                                    let inCombo = !winCardsB.isEmpty && winCardsB.contains(card.raw)
                                    let comboDimmed = !winCardsB.isEmpty && !inCombo
                                    PlayingCardView(
                                        card: card,
                                        width: cardW,
                                        height: cardH,
                                        dimmed: comboDimmed,
                                        fourColorDeck: fourColorDeck,
                                        isWinningHighlight: inCombo
                                    )
                                    .shadow(color: inCombo ? PokerColors.goldBright.opacity(0.50) : .clear, radius: inCombo ? 6 : 0)
                                    .offset(y: inCombo ? -4 : 0)
                                    .opacity(comboDimmed ? 0.45 : 1.0)
                                } else {
                                    Spacer().frame(width: cardW, height: cardH)
                                }
                            }
                        }
                    }

                    if !frame.rabbitHunt.isEmpty {
                        Text("RABBIT HUNT")
                            .font(.system(size: isCompactPreview ? 8.5 : 10, weight: .bold))
                            .foregroundStyle(PokerColors.goldBright)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color(hex: 0x05100D).opacity(0.75), in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.borderGold.opacity(0.65), lineWidth: 1))
                    }
                }
                .position(x: w / 2, y: h / 2 + (isCompactPreview ? 0 : -8))

                // Seats + Street Bet Casino Chip Pills
                ForEach(geom.seats, id: \.visualSlot) { pos in
                    let seatIdx = (pos.visualSlot + heroSeatNum) % totalSlots
                    if let st = frame.seats[seatIdx] {
                        let participant = participantsBySeat[seatIdx]
                        let isHeroSeat = st.userId != nil && st.userId == heroUserId && heroUserId > 0
                        let isActing = !hasAnyWinner && frame.actingSeat == seatIdx
                        let hasShowdownReveal = (participant?.revealedMask ?? 0) != 0
                        let isLeftSide = pos.centerX < geom.cx - geom.rx * 0.25
                        let isRightSide = pos.centerX > geom.cx + geom.rx * 0.25
                        let isSideMidSeat = geom.compact && abs(pos.centerY - geom.cy) < geom.ry * 0.35

                        seatPod(
                            st: st,
                            seatIdx: seatIdx,
                            isHeroSeat: isHeroSeat,
                            isLeftSide: isLeftSide,
                            isRightSide: isRightSide,
                            isSideMidSeat: isSideMidSeat,
                            compact: geom.compact,
                            isCompactPreview: isCompactPreview,
                            blindSeats: blindSeats,
                            isActing: isActing,
                            hasShowdownReveal: hasShowdownReveal,
                            hasAnyWinner: hasAnyWinner,
                            winCardsAll: winCardsAll,
                            bigBlind: effectiveBb,
                            avatarId: participant?.avatarId
                        )
                        .position(x: CGFloat(pos.centerX), y: CGFloat(pos.centerY))
                        .zIndex(isActing ? 8 : 1)

                        if !hasAnyWinner || st.wonAmount > 0 {
                            seatActionBadge(
                                st: st,
                                hasAnyWinner: hasAnyWinner,
                                bigBlind: effectiveBb
                            )
                            .position(
                                x: CGFloat(pos.centerX),
                                y: CGFloat(pos.centerY) + (isCompactPreview ? -4 : 2)
                            )
                            .zIndex(10)
                        }

                        if st.streetBet > 0 && !hasAnyWinner {
                            let betCenter = computeBetChipCenter(
                                pos: pos,
                                geom: geom,
                                heroInDock: false,
                                hasDualBoard: frame.hasBoardB,
                                isReplay: isCompactPreview
                            )
                            betChipPill(
                                amount: st.streetBet,
                                bigBlind: effectiveBb,
                                compact: isCompactPreview
                            )
                            .position(x: CGFloat(betCenter.x), y: CGFloat(betCenter.y))
                            .zIndex(6)
                        }
                    }
                }
            }
            .onAppear {
                if actingTarget.hasActor {
                    spotlightAngle = actingTarget.targetAngle
                    spotlightVisible = true
                }
            }
            .onChange(of: frame.actingSeat) { _, _ in
                updateSpotlight(hasActor: actingTarget.hasActor, targetAngle: actingTarget.targetAngle)
            }
            .onChange(of: hasAnyWinner) { _, _ in
                updateSpotlight(hasActor: actingTarget.hasActor, targetAngle: actingTarget.targetAngle)
            }
        }
    }

    private func updateSpotlight(hasActor: Bool, targetAngle: Double) {
        if hasActor {
            if spotlightVisible {
                var delta = targetAngle - spotlightAngle
                while delta > .pi { delta -= 2 * .pi }
                while delta < -.pi { delta += 2 * .pi }
                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                    spotlightAngle += delta
                }
            } else {
                spotlightAngle = targetAngle
                withAnimation(.easeInOut(duration: 0.22)) {
                    spotlightVisible = true
                }
            }
        } else {
            withAnimation(.easeInOut(duration: 0.22)) {
                spotlightVisible = false
            }
        }
    }

    private func stadiumTableBackground(
        width: CGFloat,
        height: CGFloat,
        compact: Bool,
        isCompactPreview: Bool
    ) -> some View {
        Canvas { context, size in
            let padX = size.width * (isCompactPreview ? 0.065 : (compact ? 0.105 : 0.145))
            let padTop = size.height * (isCompactPreview ? 0.045 : (compact ? 0.085 : 0.115))
            let padBottom = size.height * (isCompactPreview ? 0.045 : (compact ? 0.125 : 0.165))
            let ovalW = max(20, size.width - padX * 2)
            let ovalH = max(20, size.height - padTop - padBottom)
            let corner = min(ovalW, ovalH) * (isCompactPreview ? 0.44 : 0.42)
            let feltCenterY = padTop + ovalH / 2

            // Outer wood rail
            let railRect = CGRect(x: padX - 7, y: padTop - 7, width: ovalW + 14, height: ovalH + 14)
            context.fill(
                Path(roundedRect: railRect, cornerRadius: corner + 7),
                with: .color(PokerColors.railWood)
            )

            // Gold trim
            let trimRect = CGRect(x: padX - 2, y: padTop - 2, width: ovalW + 4, height: ovalH + 4)
            context.stroke(
                Path(roundedRect: trimRect, cornerRadius: corner + 2),
                with: .color(PokerColors.borderGold),
                lineWidth: 1.6
            )

            // Radial felt fill
            let feltRect = CGRect(x: padX, y: padYOrTop(padTop), width: ovalW, height: ovalH)
            context.fill(
                Path(roundedRect: feltRect, cornerRadius: corner),
                with: .radialGradient(
                    Gradient(colors: [PokerColors.feltCenter, PokerColors.feltEdge]),
                    center: CGPoint(x: size.width / 2, y: feltCenterY),
                    startRadius: 0,
                    endRadius: max(ovalW, ovalH) * 0.65
                )
            )

            // Subtle inner casino betting line ring
            let inset: CGFloat = 11
            if ovalW > inset * 3 && ovalH > inset * 3 {
                let innerRect = CGRect(
                    x: padX + inset,
                    y: padTop + inset,
                    width: ovalW - inset * 2,
                    height: ovalH - inset * 2
                )
                context.stroke(
                    Path(roundedRect: innerRect, cornerRadius: max(10, corner - inset)),
                    with: .color(PokerColors.borderGold.opacity(0.32)),
                    lineWidth: 1.0
                )
            }
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }

    private func padYOrTop(_ v: CGFloat) -> CGFloat { v }

    private func seatPod(
        st: ReplaySeatState,
        seatIdx: Int,
        isHeroSeat: Bool,
        isLeftSide: Bool,
        isRightSide: Bool,
        isSideMidSeat: Bool,
        compact: Bool,
        isCompactPreview: Bool,
        blindSeats: ReplayBlindSeats,
        isActing: Bool,
        hasShowdownReveal: Bool,
        hasAnyWinner: Bool,
        winCardsAll: Set<Int>,
        bigBlind: Int64,
        avatarId: String?
    ) -> some View {
        let isFourPlusCards = st.holeCards.count >= 4
        let cardW: CGFloat = {
            if isCompactPreview {
                if isFourPlusCards { return compact ? 15 : 17 }
                return compact ? 18 : 21
            }
            if isFourPlusCards { return compact ? 16 : 19 }
            return compact ? 20 : 24
        }()
        let cardH: CGFloat = {
            if isCompactPreview {
                if isFourPlusCards { return compact ? 21 : 24 }
                return compact ? 25 : 30
            }
            if isFourPlusCards { return compact ? 23 : 27 }
            return compact ? 28 : 34
        }()
        let showCards = !st.holeCards.isEmpty && !(st.folded && !hasShowdownReveal)
        let avatarSize: CGFloat = isCompactPreview ? (compact ? 22 : 26) : (compact ? 38 : 46)
        let dealerSize: CGFloat = isCompactPreview ? 15 : (compact ? 18 : 20)
        let nameplateMinW: CGFloat = isCompactPreview ? 48 : (compact ? 56 : 64)
        let nameplateMaxW: CGFloat = isCompactPreview ? (compact ? 62 : 78) : (compact ? 76 : 86)
        let nameplateOffsetX: CGFloat = isLeftSide ? -4 : (isRightSide ? 4 : 0)
        let cardsOffsetX: CGFloat = (isSideMidSeat && isLeftSide) ? -6 : ((isSideMidSeat && isRightSide) ? 6 : 0)
        let avatarBorder: Color? = {
            if isActing { return nil }
            if st.wonAmount > 0 { return PokerColors.goldBright }
            if isHeroSeat { return PokerColors.emeraldAction }
            if st.folded { return Color(hex: 0x666666).opacity(0.35) }
            return Color.white.opacity(0.60)
        }()
        let initialsFallback = String(st.displayName.prefix(2)).uppercased()
        let cleanFallback = initialsFallback.isEmpty ? "P\(seatIdx + 1)" : initialsFallback
        let blindLabel: String? = {
            if blindSeats.straddleSeat == seatIdx { return "STR" }
            if blindSeats.sbSeat == seatIdx { return "SB" }
            if blindSeats.bbSeat == seatIdx { return "BB" }
            return nil
        }()

        return ZStack(alignment: .top) {
            VStack(spacing: 0) {
                ZStack {
                    PokerAvatarBadge(
                        avatarId: avatarId,
                        displayName: st.displayName,
                        size: avatarSize,
                        fallbackText: cleanFallback,
                        borderColor: avatarBorder,
                        borderWidth: isActing ? 0 : 2,
                        bgFallback: st.folded
                            ? Color(hex: 0x181818).opacity(0.55)
                            : PokerColors.surfaceElevated,
                        initialColor: st.folded ? PokerColors.textMuted : PokerColors.textPrimary
                    )
                    .background {
                        if isActing {
                            ZStack {
                                Circle()
                                    .fill(
                                        RadialGradient(
                                            colors: [PokerColors.signalGood.opacity(0.42), PokerColors.signalGood.opacity(0.0)],
                                            center: .center,
                                            startRadius: 0,
                                            endRadius: (avatarSize + 24) / 2
                                        )
                                    )
                                    .frame(width: avatarSize + 24, height: avatarSize + 24)
                                Circle()
                                    .stroke(PokerColors.signalGood, lineWidth: 3)
                                    .frame(width: avatarSize + 4, height: avatarSize + 4)
                            }
                        }
                    }
                    .overlay(alignment: .trailing) {
                        if replay.dealerSeat == seatIdx {
                            Text("D")
                                .font(.system(size: isCompactPreview ? 8 : (compact ? 9 : 10), weight: .black))
                                .foregroundStyle(Color(hex: 0x1A1304))
                                .frame(width: dealerSize, height: dealerSize)
                                .background(Color(hex: 0xFAF8F2), in: Circle())
                                .overlay(Circle().strokeBorder(PokerColors.goldBright, lineWidth: 1.5))
                                .offset(x: isCompactPreview ? 6 : 9)
                        }
                    }
                    .overlay(alignment: .leading) {
                        if let blindLabel {
                            let blindBg: Color = blindLabel == "STR"
                                ? Color(hex: 0x7C3AED)
                                : (blindLabel == "SB" ? Color(hex: 0x1D6FA5) : Color(hex: 0xD97706))
                            Text(blindLabel)
                                .font(.system(size: isCompactPreview ? 7 : (compact ? 8 : 9), weight: .heavy))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, isCompactPreview ? 3 : 4)
                                .padding(.vertical, 1.5)
                                .background(blindBg, in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.85), lineWidth: 1))
                                .offset(x: isCompactPreview ? -7 : -10)
                        }
                    }
                }

                VStack(spacing: 1) {
                    Text(st.displayName)
                        .font(.system(size: isCompactPreview ? 9 : (compact ? 10 : 11), weight: .medium))
                        .foregroundStyle(PokerColors.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(formatChipAmount(chips: st.stack, bigBlind: bigBlind, displayInBigBlinds: displayInBigBlinds))
                        .font(.system(size: isCompactPreview ? 9 : (compact ? 10 : 11.5), weight: .heavy).monospacedDigit())
                        .foregroundStyle(st.wonAmount > 0 ? PokerColors.signalGood : PokerColors.goldBright)
                        .lineLimit(1)
                }
                .frame(minWidth: nameplateMinW, maxWidth: nameplateMaxW)
                .padding(.horizontal, (isCompactPreview || compact) ? 5 : 7)
                .padding(.vertical, (isCompactPreview || compact) ? 2 : 3)
                .background(
                    Color(hex: 0x0A1813).opacity(isActing ? 0.94 : 0.90),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isActing ? PokerColors.signalGood.opacity(0.14) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            st.wonAmount > 0
                                ? PokerColors.goldBright
                                : (isActing ? PokerColors.signalGood : PokerColors.borderSubtle),
                            lineWidth: (st.wonAmount > 0 || isActing) ? 1.5 : 1
                        )
                )
                .shadow(color: isActing ? PokerColors.signalGood.opacity(0.42) : (st.wonAmount > 0 ? PokerColors.gold.opacity(0.30) : .clear), radius: (isActing || st.wonAmount > 0) ? 6 : 0)
                .offset(x: nameplateOffsetX, y: -4)
            }

            if showCards {
                HStack(spacing: isFourPlusCards ? 1 : 2) {
                    ForEach(Array(st.holeCards.prefix(4).enumerated()), id: \.offset) { _, card in
                        let isWinHole = hasAnyWinner && st.wonAmount > 0 && card != nil && winCardsAll.contains(card!.raw)
                        PlayingCardView(
                            card: card,
                            width: cardW,
                            height: cardH,
                            fourColorDeck: fourColorDeck,
                            isWinningHighlight: isWinHole
                        )
                        .shadow(color: isWinHole ? PokerColors.goldBright.opacity(0.50) : .clear, radius: isWinHole ? 5 : 0)
                        .offset(y: isWinHole ? -3 : 0)
                    }
                }
                .offset(x: cardsOffsetX, y: -(cardH + (isCompactPreview ? 2 : 4)))
                .zIndex(7)
            }
        }
        .scaleEffect(isActing ? 1.05 : 1.0)
        .animation(.easeInOut(duration: 0.18), value: isActing)
        .opacity(st.folded ? 0.48 : 1.0)
    }

    @ViewBuilder
    private func seatActionBadge(st: ReplaySeatState, hasAnyWinner: Bool, bigBlind: Int64) -> some View {
        if st.wonAmount > 0 {
            Text("+\(formatChipAmount(chips: st.wonAmount, bigBlind: bigBlind, displayInBigBlinds: displayInBigBlinds))")
                .font(.system(size: 9.5, weight: .heavy).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 1.5)
                .background(PokerColors.emeraldAction, in: Capsule())
                .overlay(Capsule().strokeBorder(PokerColors.goldBright, lineWidth: 1))
        } else if !hasAnyWinner, let actionLabel = st.actionLabel {
            let badgeColor: Color = {
                if actionLabel.hasPrefix("FOLD") || actionLabel.hasPrefix("AUTO FOLD") { return PokerColors.crimsonFold }
                if actionLabel.hasPrefix("RAISE") || actionLabel.hasPrefix("BET") || actionLabel.hasPrefix("ALL") { return PokerColors.emeraldAction }
                if actionLabel.hasPrefix("CALL") { return PokerColors.callSlate }
                return Color(hex: 0x334155)
            }()
            Text(actionLabel)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(badgeColor, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.75))
        }
    }

    private func betChipPill(amount: Int64, bigBlind: Int64, compact: Bool) -> some View {
        let chipColor: Color = {
            if amount >= bigBlind * 10 { return Color(hex: 0xD99B26) }
            if amount >= bigBlind * 3 { return Color(hex: 0xC62828) }
            return Color(hex: 0x1E6BB8)
        }()
        let stacked = amount >= bigBlind * 4
        let chipHeight: CGFloat = compact ? 12 : 15
        let chipWidth: CGFloat = stacked ? (compact ? 15 : 18) : chipHeight

        return HStack(spacing: 4) {
            Canvas { context, size in
                let r = size.height / 2
                func drawChip(center: CGPoint) {
                    context.fill(
                        Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                        with: .color(chipColor)
                    )
                    for i in 0..<6 {
                        let a = Double(i) * .pi / 3.0
                        let sx = center.x + CGFloat(cos(a)) * r * 0.76
                        let sy = center.y + CGFloat(sin(a)) * r * 0.76
                        let ex = center.x + CGFloat(cos(a)) * r * 0.98
                        let ey = center.y + CGFloat(sin(a)) * r * 0.98
                        var notch = Path()
                        notch.move(to: CGPoint(x: sx, y: sy))
                        notch.addLine(to: CGPoint(x: ex, y: ey))
                        context.stroke(notch, with: .color(.white), lineWidth: 1.6)
                    }
                    let innerR = r * 0.52
                    context.stroke(
                        Path(ellipseIn: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2)),
                        with: .color(Color.white.opacity(0.85)),
                        lineWidth: 1.2
                    )
                }
                if stacked {
                    drawChip(center: CGPoint(x: r, y: r))
                    drawChip(center: CGPoint(x: r + 3, y: r))
                } else {
                    drawChip(center: CGPoint(x: r, y: r))
                }
            }
            .frame(width: chipWidth, height: chipHeight)

            Text(formatChipAmount(chips: amount, bigBlind: bigBlind, displayInBigBlinds: displayInBigBlinds))
                .font(.system(size: compact ? 9.5 : 10.5, weight: .heavy).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.leading, 4)
        .padding(.trailing, 7)
        .padding(.vertical, 2)
        .background(PokerColors.deepBg.opacity(0.88), in: Capsule())
        .overlay(Capsule().strokeBorder(PokerColors.borderGold, lineWidth: 1))
    }
}

private struct ReplaySpotlightBeamView: View, Animatable {
    var angle: Double
    var intensity: Double
    let compact: Bool
    let isCompactPreview: Bool

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(angle, intensity) }
        set {
            angle = newValue.first
            intensity = newValue.second
        }
    }

    var body: some View {
        Canvas { context, size in
            guard intensity > 0.01 else { return }
            let padX = size.width * (isCompactPreview ? 0.065 : (compact ? 0.105 : 0.145))
            let padTop = size.height * (isCompactPreview ? 0.045 : (compact ? 0.085 : 0.115))
            let padBottom = size.height * (isCompactPreview ? 0.045 : (compact ? 0.125 : 0.165))
            let ovalW = max(20, size.width - padX * 2)
            let ovalH = max(20, size.height - padTop - padBottom)
            let corner = min(ovalW, ovalH) * (isCompactPreview ? 0.44 : 0.42)
            let feltRect = CGRect(x: padX, y: padTop, width: ovalW, height: ovalH)
            context.clip(to: Path(roundedRect: feltRect, cornerRadius: corner))

            let cx = size.width / 2
            let cy = padTop + ovalH / 2
            let spread = 0.38
            let reach = hypot(ovalW, ovalH) * 0.62
            let accentColor = Color(hex: 0xF5D782)
            let tip = CGPoint(x: cx, y: cy)
            let leftPt = CGPoint(x: cx + cos(angle - spread) * reach, y: cy + sin(angle - spread) * reach)
            let rightPt = CGPoint(x: cx + cos(angle + spread) * reach, y: cy + sin(angle + spread) * reach)
            let endPt = CGPoint(x: cx + cos(angle) * reach, y: cy + sin(angle) * reach)

            var beamPath = Path()
            beamPath.move(to: tip)
            beamPath.addLine(to: leftPt)
            beamPath.addLine(to: rightPt)
            beamPath.closeSubpath()

            context.fill(
                beamPath,
                with: .linearGradient(
                    Gradient(colors: [
                        accentColor.opacity(0.03 * intensity),
                        accentColor.opacity(0.24 * intensity),
                    ]),
                    startPoint: tip,
                    endPoint: endPt
                )
            )

            let poolCenter = CGPoint(
                x: cx + cos(angle) * ovalW * 0.43,
                y: cy + sin(angle) * ovalH * 0.43
            )
            let poolRadius: CGFloat = compact ? 48 : 62
            context.fill(
                Path(ellipseIn: CGRect(
                    x: poolCenter.x - poolRadius,
                    y: poolCenter.y - poolRadius,
                    width: poolRadius * 2,
                    height: poolRadius * 2
                )),
                with: .radialGradient(
                    Gradient(colors: [
                        accentColor.opacity(0.26 * intensity),
                        Color.clear,
                    ]),
                    center: poolCenter,
                    startRadius: 0,
                    endRadius: poolRadius
                )
            )
        }
    }
}

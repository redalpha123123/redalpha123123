package dev.stareater.entity.ai;

import dev.stareater.entity.StarEaterEntity;
import net.minecraft.world.entity.ai.goal.target.NearestAttackableTargetGoal;
import net.minecraft.world.entity.player.Player;

/**
 * Targets the nearest player, seen or not. The Star-Eater senses mass, so walls, trees and hills do not hide anyone. The
 * vanilla goal always needs line of sight to pick a target, whatever its mustSee argument says.
 */
public class SenseMassGoal extends NearestAttackableTargetGoal<Player> {

    private static final int CHECK_INTERVAL = 20;

    public SenseMassGoal(StarEaterEntity boss) {
        super(boss, Player.class, CHECK_INTERVAL, false, false, null);
        this.targetConditions.ignoreLineOfSight();
    }
}

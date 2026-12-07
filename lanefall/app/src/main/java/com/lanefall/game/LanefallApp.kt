package com.lanefall.game

import android.app.Application
import com.lanefall.game.data.Repository

class LanefallApp : Application() {
    lateinit var repo: Repository
        private set

    override fun onCreate() {
        super.onCreate()
        repo = Repository(this)
    }
}

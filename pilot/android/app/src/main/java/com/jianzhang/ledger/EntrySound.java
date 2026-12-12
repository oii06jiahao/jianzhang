package com.jianzhang.ledger;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.AudioManager;
import android.media.SoundPool;
import android.provider.Settings;

final class EntrySound implements AutoCloseable {
    private final Context context;
    private final SoundPool pool;
    private final int sample;
    private boolean loaded;

    EntrySound(Context context) {
        this.context = context;
        AudioAttributes attributes = new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build();
        pool = new SoundPool.Builder().setMaxStreams(1).setAudioAttributes(attributes).build();
        pool.setOnLoadCompleteListener((source, id, status) -> loaded = status == 0);
        sample = pool.load(context, R.raw.entry_saved, 1);
    }

    void play() {
        if (!loaded || Settings.System.getInt(context.getContentResolver(),
            Settings.System.SOUND_EFFECTS_ENABLED, 1) == 0) return;
        AudioManager audio = context.getSystemService(AudioManager.class);
        if (audio == null || audio.getRingerMode() != AudioManager.RINGER_MODE_NORMAL) return;
        pool.play(sample, 0.7f, 0.7f, 1, 0, 1f);
    }

    @Override
    public void close() {
        pool.setOnLoadCompleteListener(null);
        pool.release();
    }
}

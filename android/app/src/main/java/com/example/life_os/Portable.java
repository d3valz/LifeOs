package com.example.life_os;

import java.nio.ByteBuffer;
import java.security.SecureRandom;
import java.util.Arrays;
import javax.crypto.Cipher;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.PBEKeySpec;
import javax.crypto.spec.SecretKeySpec;

/** Version 1 authenticates the header and the entire logical database together. */
public final class Portable {
    static final int LIMIT = 16 * 1024 * 1024;
    static final byte[] MAGIC = {76,73,70,69,79,83,1};
    private Portable() {}

    private static Cipher cipher(int mode, char[] password, byte[] salt, byte[] nonce) throws Exception {
        if (password.length < 12) throw new IllegalArgumentException();
        PBEKeySpec spec = new PBEKeySpec(password, salt, 600000, 256);
        Arrays.fill(password, '\0');
        try {
            byte[] key = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).getEncoded();
            try {
                Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
                cipher.init(mode, new SecretKeySpec(key,"AES"), new GCMParameterSpec(128,nonce));
                cipher.updateAAD(MAGIC);
                cipher.updateAAD(salt);
                cipher.updateAAD(nonce);
                return cipher;
            } finally { Arrays.fill(key,(byte)0); }
        } finally { spec.clearPassword(); }
    }

    public static byte[] seal(byte[] plain, char[] password) throws Exception {
        if (plain.length > LIMIT) throw new IllegalArgumentException();
        SecureRandom random = new SecureRandom();
        byte[] salt = new byte[16], nonce = new byte[12];
        random.nextBytes(salt);
        random.nextBytes(nonce);
        byte[] data = cipher(Cipher.ENCRYPT_MODE,password,salt,nonce).doFinal(plain);
        return ByteBuffer.allocate(35+data.length).put(MAGIC).put(salt).put(nonce).put(data).array();
    }

    public static byte[] open(byte[] data, char[] password) throws Exception {
        if (data.length < 51 || data.length > LIMIT+51) throw new IllegalArgumentException();
        ByteBuffer buffer = ByteBuffer.wrap(data);
        byte[] magic = new byte[7], salt = new byte[16], nonce = new byte[12];
        buffer.get(magic).get(salt).get(nonce);
        if (!Arrays.equals(magic,MAGIC)) throw new IllegalArgumentException();
        return cipher(Cipher.DECRYPT_MODE,password,salt,nonce).doFinal(data,35,data.length-35);
    }
}
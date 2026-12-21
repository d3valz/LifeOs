package com.example.life_os;
import java.util.Arrays;
public class PortableTest {
 public static void main(String[] args) throws Exception {
    String password = "test-only-passphrase";
    byte[] source = new byte[]{0,1,2,3};
    byte[] sealed = Portable.seal(source,password.toCharArray());
    if (!Arrays.equals(source,Portable.open(sealed,password.toCharArray()))) throw new AssertionError();
    if (Arrays.equals(sealed, Portable.seal(source,password.toCharArray()))) throw new AssertionError();
    try {Portable.open(sealed,"wrong-passphrase".toCharArray()); throw new AssertionError();}
    catch(java.security.GeneralSecurityException expected) {}
    sealed[35]^=1;
    try {Portable.open(sealed,password.toCharArray()); throw new AssertionError();}
    catch(java.security.GeneralSecurityException expected) {}
    System.out.println("Portable round trip, randomness, wrong password and tampering passed");
 }
}
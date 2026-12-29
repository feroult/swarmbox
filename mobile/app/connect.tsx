import { useRouter } from 'expo-router';
import { useState } from 'react';
import { Image, KeyboardAvoidingView, Platform, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { connect } from '../src/ui/boxes';
import { Button, Field } from '../src/ui/parts';
import { feel } from '../src/ui/phone';
import { space, useColors } from '../src/ui/theme';
import { saying, t } from '../src/ui/words';

export default function Connect() {
  const c = useColors();
  const router = useRouter();
  const insets = useSafeAreaInsets();
  const [address, setAddress] = useState('');
  const [step, setStep] = useState<'connecting' | 'signing' | 'pairing' | null>(null);
  const [error, setError] = useState<string | null>(null);
  const go = async () => {
    setError(null);
    try { await connect(address, setStep); router.replace('/'); } catch (err) { feel.bad(); setError(saying(err)); } finally { setStep(null); }
  };
  return (
    <KeyboardAvoidingView behavior={Platform.OS === 'ios' ? 'padding' : undefined} style={{ flex: 1, backgroundColor: c.bg, justifyContent: 'center', paddingTop: insets.top, paddingBottom: insets.bottom }}>
      <View style={{ width: '100%', maxWidth: 440, alignSelf: 'center', padding: space.xl, gap: space.l }}>
        <Image source={require('../assets/icon.png')} accessibilityIgnoresInvertColors style={{ width: 84, height: 84, borderRadius: 20, alignSelf: 'center' }} />
        <Text accessibilityRole="header" style={{ color: c.text, fontSize: 28, fontWeight: '700', textAlign: 'center' }}>{t('welcome')}</Text>
        <View style={{ height: space.s }} />
        <Field accessibilityLabel={t('address')} placeholder="web.example.com" value={address} onChangeText={(v) => { setAddress(v); setError(null); }} autoCapitalize="none" autoCorrect={false} keyboardType="url" textContentType="URL" returnKeyType="go" onSubmitEditing={go} editable={!step} />
        <Text accessibilityLiveRegion="polite" style={{ color: error ? c.bad : c.muted, fontSize: 15, lineHeight: 21, textAlign: 'center' }}>{error ?? (step ? t(step) : `${t('address')}. ${t('address_about')}`)}</Text>
        <Button title={t('connect')} busy={Boolean(step)} disabled={!address.trim()} onPress={go} />
      </View>
    </KeyboardAvoidingView>
  );
}

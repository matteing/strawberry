import berry from "./assets/berry.svg";
import key from "./assets/key.svg";
import keyring from "./assets/keyring.svg";
import mail from "./assets/mail.svg";
import kit from "./assets/kit.svg";

const images = { berry, key, keyring, mail, kit };
export type IconName = keyof typeof images;
export function Icon({ name }: { name: IconName }) {
  return (
    <img className="jam-icon" src={images[name]} alt="" draggable={false} />
  );
}
